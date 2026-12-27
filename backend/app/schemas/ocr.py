"""Strict Pydantic v2 schemas for integrated Gemini AI Document Intelligence (OCR)."""

from __future__ import annotations

from datetime import datetime
from typing import Any, Literal, Optional

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

from ..models.enums import (
    DocumentType,
    DuplicateReason,
    OcrJobStatus,
    RecordVerificationState,
)

CANONICAL_EXTRACTION_FIELDS: tuple[str, ...] = (
    "full_name",
    "beneficiary_reference",
    "family_size",
    "shelter",
    "phone_number",
    "need_category",
    "aid_category",
    "aid_delivery_date",
    "organization_name",
    "record_status",
)

MODEL_CONFIDENCE_DISCLAIMER = (
    "Model confidence scores are AI estimates only and do NOT represent verified "
    "humanitarian facts. Human review and explicit approval are mandatory before import."
)


class ExtractedRecordFields(BaseModel):
    """Structured humanitarian fields extracted by Gemini.

    Missing or unreadable values MUST remain `None` — never guessed.
    Arabic names and text are preserved verbatim.
    """

    model_config = ConfigDict(extra="forbid")

    full_name: Optional[str] = None
    beneficiary_reference: Optional[str] = None
    family_size: Optional[int] = Field(default=None, ge=1, le=50)
    shelter: Optional[str] = None
    phone_number: Optional[str] = None
    need_category: Optional[str] = None
    aid_category: Optional[str] = None
    aid_delivery_date: Optional[str] = None
    organization_name: Optional[str] = None
    record_status: Optional[str] = None

    @field_validator(
        "full_name",
        "beneficiary_reference",
        "shelter",
        "phone_number",
        "need_category",
        "aid_category",
        "aid_delivery_date",
        "organization_name",
        "record_status",
        mode="before",
    )
    @classmethod
    def _empty_string_to_none(cls, value: Any) -> Optional[str]:
        if value is None:
            return None
        if isinstance(value, (int, float)):
            value = str(value)
        if not isinstance(value, str):
            raise ValueError("Field value must be a string or null.")
        stripped = value.strip()
        if not stripped or stripped.lower() in {"null", "n/a", "none", "unknown"}:
            return None
        return stripped


class GeminiExtractedRecord(BaseModel):
    model_config = ConfigDict(extra="forbid")

    source_page: int = Field(default=1, ge=1)
    source_row: Optional[int] = Field(default=None, ge=1)
    fields: ExtractedRecordFields
    field_confidence: dict[str, float] = Field(default_factory=dict)
    missing_fields: list[str] = Field(default_factory=list)
    ambiguous_fields: list[str] = Field(default_factory=list)
    extraction_warnings: list[str] = Field(default_factory=list)

    @field_validator("field_confidence")
    @classmethod
    def _validate_confidence(cls, value: dict[str, float]) -> dict[str, float]:
        validated: dict[str, float] = {}
        for key, score in value.items():
            if key not in CANONICAL_EXTRACTION_FIELDS:
                raise ValueError(f"Unsupported confidence field key: {key}")
            if not (0.0 <= float(score) <= 1.0):
                raise ValueError(
                    f"Confidence score for {key} must be between 0.0 and 1.0."
                )
            validated[key] = round(float(score), 4)
        return validated

    @field_validator("missing_fields", "ambiguous_fields")
    @classmethod
    def _validate_field_names(cls, values: list[str]) -> list[str]:
        cleaned: list[str] = []
        for name in values:
            if name not in CANONICAL_EXTRACTION_FIELDS:
                raise ValueError(f"Unsupported extraction field name: {name}")
            if name not in cleaned:
                cleaned.append(name)
        return cleaned

    @model_validator(mode="after")
    def _sync_missing_fields(self) -> "GeminiExtractedRecord":
        dumped = self.fields.model_dump()
        for field_name, val in dumped.items():
            if val is None and field_name not in self.missing_fields:
                self.missing_fields.append(field_name)
            elif val is not None and field_name in self.missing_fields:
                self.missing_fields.remove(field_name)
        return self


class GeminiDocumentExtractionPayload(BaseModel):
    model_config = ConfigDict(extra="forbid")

    document_type: DocumentType
    extracted_records: list[GeminiExtractedRecord] = Field(default_factory=list)
    field_confidence: dict[str, float] = Field(default_factory=dict)
    missing_fields: list[str] = Field(default_factory=list)
    ambiguous_fields: list[str] = Field(default_factory=list)
    extraction_warnings: list[str] = Field(default_factory=list)
    source_page: int = Field(default=1, ge=1)
    source_row: Optional[int] = Field(default=None, ge=1)

    @field_validator("field_confidence")
    @classmethod
    def _validate_doc_confidence(cls, value: dict[str, float]) -> dict[str, float]:
        validated: dict[str, float] = {}
        for key, score in value.items():
            if key not in CANONICAL_EXTRACTION_FIELDS:
                raise ValueError(f"Unsupported document field_confidence key: {key}")
            if not (0.0 <= float(score) <= 1.0):
                raise ValueError(
                    f"Confidence score for {key} must be between 0.0 and 1.0."
                )
            validated[key] = round(float(score), 4)
        return validated

    @field_validator("missing_fields", "ambiguous_fields")
    @classmethod
    def _validate_doc_field_names(cls, values: list[str]) -> list[str]:
        cleaned: list[str] = []
        for name in values:
            if name not in CANONICAL_EXTRACTION_FIELDS:
                raise ValueError(f"Unsupported document field name: {name}")
            if name not in cleaned:
                cleaned.append(name)
        return cleaned


class OcrDuplicateWarningSchema(BaseModel):
    model_config = ConfigDict(extra="forbid")

    warning_id: str
    reason: DuplicateReason
    existing_record_id: str
    existing_display_name: Optional[str] = None
    existing_beneficiary_reference: Optional[str] = None
    existing_shelter: Optional[str] = None
    existing_aid_category: Optional[str] = None
    existing_aid_delivery_date: Optional[str] = None
    matched_fields: list[str]
    match_score: float = Field(ge=0.0, le=1.0)
    summary: str
    auto_merge_allowed: Literal[False] = False


class OcrJobRecordResponse(BaseModel):
    record_id: str
    job_id: str
    source_page: int
    source_row: Optional[int]
    fields: ExtractedRecordFields
    field_confidence: dict[str, float]
    missing_fields: list[str]
    ambiguous_fields: list[str]
    extraction_warnings: list[str]
    verification_state: RecordVerificationState
    verified_fields: list[str]
    duplicate_warnings: list[OcrDuplicateWarningSchema]
    human_notes: Optional[str] = None
    confidence_is_verified_fact: Literal[False] = False
    updated_at: datetime


class OcrJobResponse(BaseModel):
    job_id: str
    organization_id: str
    status: OcrJobStatus
    document_type: DocumentType
    file_name: str
    mime_type: str
    size_bytes: int
    model_used: str
    extracted_record_count: int
    duplicate_warning_count: int
    field_confidence: dict[str, float]
    missing_fields: list[str]
    ambiguous_fields: list[str]
    extraction_warnings: list[str]
    source_page: int
    source_row: Optional[int]
    confidence_disclaimer: str = MODEL_CONFIDENCE_DISCLAIMER
    auto_imported: Literal[False] = False
    consent_confirmed: bool
    retention_expires_at: datetime
    document_purged: bool = False
    error_code: Optional[str] = None
    error_message: Optional[str] = None
    created_at: datetime
    updated_at: datetime


class OcrExtractResponse(BaseModel):
    job: OcrJobResponse
    extracted_records: list[OcrJobRecordResponse]


class OcrJobRecordsListResponse(BaseModel):
    job_id: str
    document_type: DocumentType
    status: OcrJobStatus
    records: list[OcrJobRecordResponse]


class RecordPatchRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    fields: dict[str, Any] = Field(default_factory=dict)
    mark_verified: bool = True
    exclude_from_import: bool = False
    human_notes: Optional[str] = Field(default=None, max_length=1000)

    @field_validator("fields")
    @classmethod
    def _validate_patch_keys(cls, value: dict[str, Any]) -> dict[str, Any]:
        for key in value:
            if key not in CANONICAL_EXTRACTION_FIELDS:
                raise ValueError(f"Unknown extraction field: {key}")
        return value


class ApproveJobRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    human_approved: bool
    duplicate_warnings_acknowledged: bool = False
    record_ids: Optional[list[str]] = None
    reviewer_notes: Optional[str] = Field(default=None, max_length=1000)


class ApproveJobResponse(BaseModel):
    job_id: str
    status: OcrJobStatus
    imported_count: int
    imported_record_ids: list[str]
    skipped_record_ids: list[str]
    auto_merged_count: Literal[0] = 0
    document_purged: bool
    approved_at: datetime


class CancelJobResponse(BaseModel):
    job_id: str
    status: OcrJobStatus
    document_purged: bool
    cancelled_at: datetime
