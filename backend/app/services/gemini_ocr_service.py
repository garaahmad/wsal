"""Official Google GenAI SDK integration for AccessBridge Document Intelligence
and server-side AI complaint formatting.

SECURITY:
- Uses `google-genai` (official Google GenAI SDK).
- `GEMINI_API_KEY` and `GEMINI_MODEL` are read exclusively on the backend.
- Enforces strict JSON schema validation before persisting OCR outputs.
- Never fabricates OCR extraction results when Gemini is unconfigured or unavailable.
"""

from __future__ import annotations

import asyncio
import json
import logging
import time
from typing import Protocol

from google import genai
from google.genai import errors as genai_errors
from google.genai import types
from pydantic import BaseModel, ValidationError

from ..core.config import Settings
from ..core.logging_utils import get_safe_logger, log_safe_event
from ..models.enums import ComplaintCategory
from ..schemas.ocr import GeminiDocumentExtractionPayload

DOCUMENT_INTELLIGENCE_SYSTEM_PROMPT = """
You are the AccessBridge Humanitarian Document Intelligence extractor.
Analyze the attached image or multi-page PDF document (tables, spreadsheets exported as PDF,
scanned Arabic documents, English documents, handwritten or printed forms).

STRICT EXTRACTION RULES:
1. Identify `document_type` from the allowed enum values.
2. Extract every distinct row or person/service entry into `extracted_records`, recording exact
   1-indexed `source_page` and `source_row` (if tabular or listed).
3. Extract ONLY the following structured fields when clearly present in the document:
   - full_name
   - beneficiary_reference
   - family_size (integer >= 1)
   - shelter
   - phone_number
   - need_category
   - aid_category
   - aid_delivery_date (YYYY-MM-DD when unambiguous, otherwise null + add to ambiguous_fields)
   - organization_name
   - record_status
4. ARABIC PRESERVATION: Preserve Arabic names, Palestinian/Levantine place names, and text
   EXACTLY as written in Arabic script. Do NOT transliterate, translate, or alter Arabic spelling.
5. NEVER GUESS MISSING VALUES: If a field is absent, cut off, smudged, blank, or unreadable,
   return `null` for that field and include its key in `missing_fields`.
6. AMBIGUITY & LOW QUALITY: If a value is partially legible, blurry, struck through, or uncertain,
   list its key in `ambiguous_fields`, assign a low `field_confidence` score (0.0 to 1.0), and
   explain the issue briefly in `extraction_warnings` (without inventing facts).
7. Confidence scores in `field_confidence` represent model estimation ONLY, NOT verified facts.
8. Return ONLY valid JSON conforming strictly to the provided response schema.
""".strip()


class GeminiExtractionError(Exception):
    def __init__(self, message: str, *, code: str, http_status: int) -> None:
        super().__init__(message)
        self.message = message
        self.code = code
        self.http_status = http_status


class GeminiConfigurationError(GeminiExtractionError):
    def __init__(self, message: str) -> None:
        super().__init__(message, code="gemini_not_configured", http_status=503)


class GeminiRateLimitError(GeminiExtractionError):
    def __init__(self, message: str) -> None:
        super().__init__(message, code="gemini_rate_limited", http_status=429)


class GeminiTimeoutError(GeminiExtractionError):
    def __init__(self, message: str) -> None:
        super().__init__(message, code="gemini_timeout", http_status=504)


class GeminiInvalidJsonError(GeminiExtractionError):
    def __init__(self, message: str) -> None:
        super().__init__(message, code="gemini_invalid_json", http_status=502)


class GeminiUpstreamApiError(GeminiExtractionError):
    def __init__(self, message: str) -> None:
        super().__init__(message, code="gemini_api_failure", http_status=502)


class DocumentExtractor(Protocol):
    @property
    def model_name(self) -> str: ...

    async def extract_document(
        self,
        *,
        file_bytes: bytes,
        mime_type: str,
        document_hint: str | None = None,
        job_id: str | None = None,
        organization_id: str | None = None,
    ) -> GeminiDocumentExtractionPayload: ...


class _ComplaintDraftPayload(BaseModel):
    suggested_category: ComplaintCategory
    formatted_subject: str
    formatted_description: str


class GoogleGeminiDocumentExtractor:
    """Primary Gemini document intelligence extractor using `google-genai` SDK."""

    def __init__(
        self,
        settings: Settings,
        *,
        logger: logging.Logger | None = None,
    ) -> None:
        self._settings = settings
        self._logger = logger or get_safe_logger("accessbridge.gemini_ocr")
        self._client: genai.Client | None = None

    @property
    def model_name(self) -> str:
        return self._settings.gemini_model

    def _get_client(self) -> genai.Client:
        if not self._settings.gemini_api_key:
            raise GeminiConfigurationError(
                "GEMINI_API_KEY is not configured on the backend server."
            )
        if self._client is None:
            timeout_ms = int(self._settings.gemini_timeout_seconds * 1000)
            self._client = genai.Client(
                api_key=self._settings.gemini_api_key,
                http_options=types.HttpOptions(timeout=timeout_ms),
            )
        return self._client

    async def extract_document(
        self,
        *,
        file_bytes: bytes,
        mime_type: str,
        document_hint: str | None = None,
        job_id: str | None = None,
        organization_id: str | None = None,
    ) -> GeminiDocumentExtractionPayload:
        client = self._get_client()
        max_attempts = self._settings.gemini_max_retries + 1
        last_error: GeminiExtractionError | None = None

        for attempt in range(1, max_attempts + 1):
            started = time.monotonic()
            try:
                raw_text = await asyncio.wait_for(
                    asyncio.to_thread(
                        self._invoke_sdk_sync,
                        client,
                        file_bytes,
                        mime_type,
                        document_hint,
                    ),
                    timeout=self._settings.gemini_timeout_seconds,
                )
                payload = self.validate_raw_response(raw_text)
                latency_ms = int((time.monotonic() - started) * 1000)
                log_safe_event(
                    self._logger,
                    logging.INFO,
                    "gemini_extraction_succeeded",
                    job_id=job_id,
                    organization_id=organization_id,
                    model=self.model_name,
                    mime_type=mime_type,
                    size_bytes=len(file_bytes),
                    document_type=payload.document_type.value,
                    record_count=len(payload.extracted_records),
                    latency_ms=latency_ms,
                    attempt=attempt,
                )
                return payload
            except TimeoutError as exc:
                last_error = GeminiTimeoutError(
                    f"Gemini document extraction timed out after "
                    f"{self._settings.gemini_timeout_seconds:.0f}s."
                )
                log_safe_event(
                    self._logger,
                    logging.WARNING,
                    "gemini_extraction_timeout",
                    job_id=job_id,
                    organization_id=organization_id,
                    model=self.model_name,
                    error_code=last_error.code,
                    attempt=attempt,
                )
                if attempt >= max_attempts:
                    raise last_error from exc
            except genai_errors.APIError as exc:
                status_code = getattr(exc, "code", None) or 502
                if status_code == 429:
                    last_error = GeminiRateLimitError(
                        "Gemini API rate limit reached. Please retry shortly."
                    )
                    log_safe_event(
                        self._logger,
                        logging.WARNING,
                        "gemini_rate_limited",
                        job_id=job_id,
                        organization_id=organization_id,
                        model=self.model_name,
                        error_code=last_error.code,
                        attempt=attempt,
                    )
                    if attempt < max_attempts:
                        await asyncio.sleep(min(2.0 ** (attempt - 1), 4.0))
                        continue
                    raise last_error from exc

                last_error = GeminiUpstreamApiError(
                    f"Gemini API request failed (HTTP {status_code})."
                )
                log_safe_event(
                    self._logger,
                    logging.ERROR,
                    "gemini_api_error",
                    job_id=job_id,
                    organization_id=organization_id,
                    model=self.model_name,
                    error_code=last_error.code,
                    attempt=attempt,
                )
                if status_code >= 500 and attempt < max_attempts:
                    await asyncio.sleep(min(1.5 * attempt, 3.0))
                    continue
                raise last_error from exc
            except GeminiExtractionError:
                raise
            except Exception as exc:
                raise GeminiUpstreamApiError(
                    "Unexpected backend error during Gemini document extraction."
                ) from exc

        assert last_error is not None
        raise last_error

    def _invoke_sdk_sync(
        self,
        client: genai.Client,
        file_bytes: bytes,
        mime_type: str,
        document_hint: str | None,
    ) -> str:
        prompt_text = (
            "Extract all structured humanitarian records from this document into JSON. "
            "Preserve Arabic text verbatim, never guess missing values, and return null "
            "for missing or unreadable fields."
        )
        if document_hint:
            prompt_text = f"{prompt_text} Expected document context: {document_hint}."

        document_part = types.Part.from_bytes(data=file_bytes, mime_type=mime_type)
        config = types.GenerateContentConfig(
            system_instruction=DOCUMENT_INTELLIGENCE_SYSTEM_PROMPT,
            temperature=0.0,
            response_mime_type="application/json",
            response_schema=GeminiDocumentExtractionPayload,
        )

        response = client.models.generate_content(
            model=self._settings.gemini_model,
            contents=[document_part, prompt_text],
            config=config,
        )
        raw_text = getattr(response, "text", None)
        if not raw_text or not isinstance(raw_text, str):
            raise GeminiInvalidJsonError(
                "Gemini returned an empty response instead of structured JSON."
            )
        return raw_text

    @staticmethod
    def validate_raw_response(raw_text: str) -> GeminiDocumentExtractionPayload:
        cleaned = raw_text.strip()
        if cleaned.startswith("```"):
            lines = cleaned.splitlines()
            if len(lines) >= 2 and lines[-1].strip() == "```":
                cleaned = "\n".join(lines[1:-1]).strip()

        try:
            parsed = json.loads(cleaned)
        except json.JSONDecodeError as exc:
            raise GeminiInvalidJsonError(
                "Gemini returned malformed JSON that failed strict schema parsing."
            ) from exc

        if not isinstance(parsed, dict):
            raise GeminiInvalidJsonError(
                "Gemini JSON response must be an object matching the extraction schema."
            )

        try:
            return GeminiDocumentExtractionPayload.model_validate(parsed)
        except ValidationError as exc:
            raise GeminiInvalidJsonError(
                f"Gemini response failed strict schema validation ({len(exc.errors())} error(s))."
            ) from exc

    async def format_complaint(
        self,
        *,
        raw_text: str,
        language: str = "en",
        category_hint: ComplaintCategory | None = None,
    ) -> tuple[ComplaintCategory, str, str, bool, str]:
        """Formats a raw user complaint into a clear structured report using Gemini.

        When GEMINI_API_KEY is not configured, transparently performs deterministic
        non-AI text structuring with `ai_assisted=False` (never impersonating AI).
        """
        cleaned_text = " ".join(raw_text.strip().split())
        if not self._settings.gemini_api_key:
            category = category_hint or _infer_complaint_category(cleaned_text)
            subject = (
                cleaned_text[:80].rstrip(".,;:")
                if len(cleaned_text) > 10
                else ("تقرير شكوى سرية" if language == "ar" else "Confidential Complaint Report")
            )
            return category, subject, cleaned_text, False, "deterministic_formatter"

        client = self._get_client()

        def _call_sync() -> str:
            system_prompt = (
                "You structure confidential humanitarian complaints clearly and objectively "
                "without inventing facts, preserving the original language (Arabic or English)."
            )
            prompt = (
                f"Language: {language}\n"
                f"Category hint: {category_hint.value if category_hint else 'auto'}\n"
                f"Original complaint:\n{cleaned_text}"
            )
            response = client.models.generate_content(
                model=self._settings.gemini_model,
                contents=[prompt],
                config=types.GenerateContentConfig(
                    system_instruction=system_prompt,
                    temperature=0.1,
                    response_mime_type="application/json",
                    response_schema=_ComplaintDraftPayload,
                ),
            )
            return getattr(response, "text", "") or ""

        try:
            raw_json = await asyncio.wait_for(
                asyncio.to_thread(_call_sync),
                timeout=self._settings.gemini_timeout_seconds,
            )
            parsed = _ComplaintDraftPayload.model_validate_json(raw_json)
            return (
                parsed.suggested_category,
                parsed.formatted_subject.strip(),
                parsed.formatted_description.strip(),
                True,
                self._settings.gemini_model,
            )
        except Exception as exc:
            raise GeminiUpstreamApiError(
                "Unable to format complaint via Gemini AI service."
            ) from exc


def _infer_complaint_category(text: str) -> ComplaintCategory:
    lowered = text.lower()
    if any(k in lowered for k in ("bribe", "corrupt", "رشوة", "فساد")):
        return ComplaintCategory.CORRUPTION
    if any(k in lowered for k in ("harass", "abuse", "violence", "تحرش", "عنف", "حماية")):
        return ComplaintCategory.PROTECTION
    if any(k in lowered for k in ("discriminat", "unfair", "تمييز")):
        return ComplaintCategory.DISCRIMINATION
    if any(k in lowered for k in ("unsafe", "danger", "hazard", "خطر", "سلامة")):
        return ComplaintCategory.SAFETY
    if any(k in lowered for k in ("misconduct", "rude", "سوء سلوك")):
        return ComplaintCategory.MISCONDUCT
    return ComplaintCategory.SERVICE_QUALITY
