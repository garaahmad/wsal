"""Strict Pydantic v2 schemas for Gemini AI Document Intelligence."""

from __future__ import annotations

from datetime import datetime
from enum import Enum
from typing import Any, Literal, Optional

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator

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


class DocumentType(str, Enum):
    FAMILY_REGISTRATION_LIST = "family_registration_list"
    HUMANITARIAN_AID_DISTRIBUTION_LIST = "humanitarian_aid_distribution_list"
    SHELTER_POPULATION_RECORD = "shelter_population_record"
    MEDICAL_ACCESSIBILITY_NEEDS_LIST = "medical_accessibility_needs_list"
    EDUCATIONAL_SERVICE_RECORD = "educational_service_record"
    LEGAL_ASSISTANCE_RECORD = "legal_assistance_record"
    ORGANIZATION_SPREADSHEET_PDF = "organization_spreadsheet_pdf"
    SCANNED_ARABIC_DOCUMENT = "scanned_arabic_document"
    ENGLISH_DOCUMENT = "english_document"
    UNKNOWN = "unknown"


class JobStatus(str, Enum):
    QUEUED = "queued"
    PROCESSING = "processing"
    PENDING_REVIEW = "pending_review"
    APPROVED = "approved"
    CANCELLED = "cancelled"
    FAILED = "failed"


class RecordVerificationState(str, Enum):
    UNVERIFIED_MODEL_OUTPUT = "unverified_model_output"
    HUMAN_EDITED_UNVERIFIED = "human_edited_unverified"
    HUMAN_VERIFIED = "human_verified"
    IMPORTED = "imported"
    EXCLUDED = "excluded"


class DuplicateMatchReason(str, Enum):
    EXACT_BENEFICIARY_REFERENCE = "exact_beneficiary_reference"
    SIMILAR_NAME = "similar_name"
    SIMILAR_FAMILY_INFO = "similar_family_info"
    POTENTIAL_DUPLICATE_AID = "potential_duplicate_aid"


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
    """Single row/record returned by Gemini with page/row provenance."""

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
        # Guarantee every null field in `fields` is reflected accurately when reported.
        dumped = self.fields.model_dump()
        for field_name, val in dumped.items():
            if val is None and field_name not in self.missing_fields:
                self.missing_fields.append(field_name)
            elif val is not None and field_name in self.missing_fields:
                self.missing_fields.remove(field_name)
        return self


class GeminiDocumentExtractionPayload(BaseModel):
    """Strict validated structured JSON returned by Gemini before persistence."""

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


class DuplicateWarningSchema(BaseModel):
    """Duplicate warning comparing an extracted record to existing AccessBridge data."""

    model_config = ConfigDict(extra="forbid")

    warning_id: str
    reason: DuplicateMatchReason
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
    """Persisted extracted record awaiting human review."""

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
    duplicate_warnings: list[DuplicateWarningSchema]
    human_notes: Optional[str] = None
    confidence_is_verified_fact: Literal[False] = False
    updated_at: datetime


class OcrJobResponse(BaseModel):
    """Extraction job metadata and high-level structured JSON summary."""

    job_id: str
    organization_id: str
    status: JobStatus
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
    """Response returned by POST /api/v1/ocr/extract."""

    job: OcrJobResponse
    extracted_records: list[OcrJobRecordResponse]


class OcrJobRecordsListResponse(BaseModel):
    """Response returned by GET /api/v1/ocr/jobs/{job_id}/records."""

    job_id: str
    document_type: DocumentType
    status: JobStatus
    records: list[OcrJobRecordResponse]


class RecordPatchRequest(BaseModel):
    """Human edits to a single extracted record before import approval."""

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
    """Explicit human approval payload for POST /api/v1/ocr/jobs/{job_id}/approve."""

    model_config = ConfigDict(extra="forbid")

    human_approved: bool
    duplicate_warnings_acknowledged: bool = False
    record_ids: Optional[list[str]] = None
    reviewer_notes: Optional[str] = Field(default=None, max_length=1000)


class ApproveJobResponse(BaseModel):
    """Transactional import confirmation response."""

    job_id: str
    status: JobStatus
    imported_count: int
    imported_record_ids: list[str]
    skipped_record_ids: list[str]
    auto_merged_count: Literal[0] = 0
    document_purged: bool
    approved_at: datetime


class CancelJobResponse(BaseModel):
    """Job cancellation and document purge confirmation."""

    job_id: str
    status: JobStatus
    document_purged: bool
    cancelled_at: datetime
