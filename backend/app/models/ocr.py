"""PostgreSQL-backed Gemini OCR Job and Extracted Record ORM models."""

from __future__ import annotations

from datetime import datetime
from typing import Any

from sqlalchemy import JSON, Boolean, DateTime, ForeignKey, Index, Integer, String, Text
from sqlalchemy.orm import Mapped, mapped_column, relationship

from ..core.database import Base
from ..core.security import utc_now
from .enums import DocumentType, OcrJobStatus, RecordVerificationState


class OcrJob(Base):
    __tablename__ = "ocr_jobs"
    __table_args__ = (
        Index("ix_ocr_jobs_org_status", "organization_id", "status"),
        Index("ix_ocr_jobs_retention", "document_purged", "retention_expires_at"),
    )

    job_id: Mapped[str] = mapped_column(String(64), primary_key=True)
    organization_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True
    )
    created_by_user_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    status: Mapped[str] = mapped_column(
        String(32), nullable=False, default=OcrJobStatus.PENDING_REVIEW.value, index=True
    )
    document_type: Mapped[str] = mapped_column(
        String(64), nullable=False, default=DocumentType.UNKNOWN.value
    )
    file_name: Mapped[str] = mapped_column(String(255), nullable=False)
    mime_type: Mapped[str] = mapped_column(String(80), nullable=False)
    size_bytes: Mapped[int] = mapped_column(Integer, nullable=False)
    storage_path: Mapped[str | None] = mapped_column(String(500), nullable=True)
    model_used: Mapped[str] = mapped_column(String(80), nullable=False)
    field_confidence_json: Mapped[dict[str, Any]] = mapped_column(JSON, nullable=False, default=dict)
    missing_fields_json: Mapped[list[Any]] = mapped_column(JSON, nullable=False, default=list)
    ambiguous_fields_json: Mapped[list[Any]] = mapped_column(JSON, nullable=False, default=list)
    extraction_warnings_json: Mapped[list[Any]] = mapped_column(JSON, nullable=False, default=list)
    source_page: Mapped[int] = mapped_column(Integer, nullable=False, default=1)
    source_row: Mapped[int | None] = mapped_column(Integer, nullable=True)
    consent_confirmed: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    consent_record_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("consent_records.id", ondelete="SET NULL"), nullable=True
    )
    retention_expires_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, index=True
    )
    document_purged: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    error_code: Mapped[str | None] = mapped_column(String(64), nullable=True)
    error_message: Mapped[str | None] = mapped_column(Text, nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utc_now
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utc_now, onupdate=utc_now
    )

    records: Mapped[list["OcrExtractedRecord"]] = relationship(
        "OcrExtractedRecord",
        back_populates="job",
        cascade="all, delete-orphan",
        order_by="OcrExtractedRecord.source_page, OcrExtractedRecord.source_row, OcrExtractedRecord.record_id",
    )


class OcrExtractedRecord(Base):
    __tablename__ = "ocr_extracted_records"
    __table_args__ = (
        Index("ix_ocr_records_job_org", "job_id", "organization_id"),
    )

    record_id: Mapped[str] = mapped_column(String(64), primary_key=True)
    job_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("ocr_jobs.job_id", ondelete="CASCADE"), nullable=False, index=True
    )
    organization_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True
    )
    source_page: Mapped[int] = mapped_column(Integer, nullable=False, default=1)
    source_row: Mapped[int | None] = mapped_column(Integer, nullable=True)
    fields_json: Mapped[dict[str, Any]] = mapped_column(JSON, nullable=False, default=dict)
    field_confidence_json: Mapped[dict[str, Any]] = mapped_column(JSON, nullable=False, default=dict)
    missing_fields_json: Mapped[list[Any]] = mapped_column(JSON, nullable=False, default=list)
    ambiguous_fields_json: Mapped[list[Any]] = mapped_column(JSON, nullable=False, default=list)
    extraction_warnings_json: Mapped[list[Any]] = mapped_column(JSON, nullable=False, default=list)
    verification_state: Mapped[str] = mapped_column(
        String(40),
        nullable=False,
        default=RecordVerificationState.UNVERIFIED_MODEL_OUTPUT.value,
    )
    verified_fields_json: Mapped[list[Any]] = mapped_column(JSON, nullable=False, default=list)
    duplicate_warnings_json: Mapped[list[Any]] = mapped_column(JSON, nullable=False, default=list)
    human_notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    imported_beneficiary_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("beneficiaries.id", ondelete="SET NULL"), nullable=True
    )
    imported_aid_record_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("aid_records.id", ondelete="SET NULL"), nullable=True
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utc_now, onupdate=utc_now
    )

    job: Mapped[OcrJob] = relationship(OcrJob, back_populates="records")
