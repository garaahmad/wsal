"""Reusable, framework-agnostic Gemini AI Document Intelligence service layer.

Separates extraction, validation, consent enforcement, organization isolation,
human review, duplicate detection, transactional approval, and retention purging
completely from FastAPI HTTP routing.
"""

from __future__ import annotations

import logging
import uuid
from pathlib import Path

from .auth import VerifiedActorContext, enforce_ocr_role, enforce_organization_access
from .config import Settings
from .gemini_client import DocumentExtractor, GeminiExtractionError
from .logging_utils import get_safe_logger, log_safe_event
from .persistence import OcrPersistencePort
from .schemas import (
    ApproveJobRequest,
    ApproveJobResponse,
    CancelJobResponse,
    JobStatus,
    OcrExtractResponse,
    OcrJobRecordResponse,
    OcrJobRecordsListResponse,
    OcrJobResponse,
    RecordPatchRequest,
)
from .storage import validate_file_magic_bytes


class OcrDomainError(Exception):
    """Framework-agnostic domain error mapped cleanly to HTTP by the router."""

    def __init__(
        self,
        message: str,
        *,
        http_status: int,
        code: str = "ocr_error",
        details: dict[str, object] | None = None,
    ) -> None:
        super().__init__(message)
        self.message = message
        self.http_status = http_status
        self.code = code
        self.details = details


class GeminiOcrService:
    """Reusable domain service consumed by the primary AccessBridge backend."""

    def __init__(
        self,
        *,
        settings: Settings,
        extractor: DocumentExtractor,
        persistence: OcrPersistencePort,
        logger: logging.Logger | None = None,
    ) -> None:
        self._settings = settings
        self._extractor = extractor
        self._persistence = persistence
        self._logger = logger or get_safe_logger()

    @property
    def model_name(self) -> str:
        return self._extractor.model_name

    async def extract_document(
        self,
        *,
        actor: VerifiedActorContext,
        file_name: str,
        mime_type: str,
        file_bytes: bytes,
        consent_confirmed: bool,
        document_hint: str | None = None,
    ) -> OcrExtractResponse:
        verified_actor = enforce_ocr_role(actor)

        if self._settings.require_explicit_consent and not consent_confirmed:
            raise OcrDomainError(
                "Explicit operator consent is required before sending humanitarian "
                "documents to external Gemini AI processing.",
                http_status=400,
                code="consent_required",
            )

        normalized_mime = (mime_type or "").lower().strip()
        if normalized_mime not in self._settings.allowed_mime_types:
            raise OcrDomainError(
                f"Unsupported document MIME type '{normalized_mime}'. "
                "Allowed types: JPEG, PNG, WEBP, HEIC, HEIF, PDF.",
                http_status=415,
                code="unsupported_media_type",
            )

        size_bytes = len(file_bytes)
        if size_bytes == 0:
            raise OcrDomainError(
                "Uploaded document is empty.",
                http_status=400,
                code="empty_document",
            )
        if size_bytes > self._settings.max_file_size_bytes:
            raise OcrDomainError(
                f"Uploaded document exceeds maximum allowed size of "
                f"{self._settings.max_file_size_bytes} bytes.",
                http_status=413,
                code="file_too_large",
            )
        if not validate_file_magic_bytes(file_bytes, normalized_mime):
            raise OcrDomainError(
                "Uploaded file content does not match its declared MIME type "
                "or appears corrupted.",
                http_status=400,
                code="invalid_file_content",
            )

        safe_file_name = Path(file_name or "upload.bin").name
        job_id = f"job-{uuid.uuid4().hex[:16]}"
        storage_path = self._persistence.save_private_upload(job_id, file_bytes)

        try:
            payload = await self._extractor.extract_document(
                file_bytes=file_bytes,
                mime_type=normalized_mime,
                document_hint=document_hint,
                job_id=job_id,
                organization_id=verified_actor.organization_id,
            )
        except GeminiExtractionError as exc:
            self._persistence.purge_file(str(storage_path))
            self._persistence.create_failed_job(
                job_id=job_id,
                organization_id=verified_actor.organization_id,
                created_by=verified_actor.user_id,
                file_name=safe_file_name,
                mime_type=normalized_mime,
                size_bytes=size_bytes,
                model_used=self._extractor.model_name,
                consent_confirmed=consent_confirmed,
                error_code=exc.code,
                error_message=exc.message,
            )
            log_safe_event(
                self._logger,
                logging.ERROR,
                "ocr_extract_failed",
                job_id=job_id,
                organization_id=verified_actor.organization_id,
                error_code=exc.code,
            )
            raise OcrDomainError(
                exc.message,
                http_status=exc.http_status,
                code=exc.code,
                details={"code": exc.code, "message": exc.message, "job_id": job_id},
            ) from exc

        job, records = self._persistence.save_extraction_job(
            job_id=job_id,
            organization_id=verified_actor.organization_id,
            created_by=verified_actor.user_id,
            file_name=safe_file_name,
            mime_type=normalized_mime,
            size_bytes=size_bytes,
            storage_path=storage_path,
            model_used=self._extractor.model_name,
            consent_confirmed=consent_confirmed,
            payload=payload,
        )
        return OcrExtractResponse(job=job, extracted_records=records)

    def get_job(
        self,
        *,
        job_id: str,
        actor: VerifiedActorContext,
    ) -> OcrJobResponse:
        verified_actor = enforce_ocr_role(actor)
        job = self._persistence.get_job(job_id)
        if job is None:
            raise OcrDomainError("OCR job not found.", http_status=404, code="not_found")
        enforce_organization_access(verified_actor, job.organization_id)
        return job

    def get_job_records(
        self,
        *,
        job_id: str,
        actor: VerifiedActorContext,
    ) -> OcrJobRecordsListResponse:
        job = self.get_job(job_id=job_id, actor=actor)
        records = self._persistence.get_job_records(job_id)
        return OcrJobRecordsListResponse(
            job_id=job.job_id,
            document_type=job.document_type,
            status=job.status,
            records=records,
        )

    def patch_record(
        self,
        *,
        job_id: str,
        record_id: str,
        body: RecordPatchRequest,
        actor: VerifiedActorContext,
    ) -> OcrJobRecordResponse:
        job = self.get_job(job_id=job_id, actor=actor)
        if job.status != JobStatus.PENDING_REVIEW:
            raise OcrDomainError(
                f"Cannot edit records when job status is '{job.status.value}'.",
                http_status=409,
                code="invalid_job_state",
            )
        try:
            updated = self._persistence.patch_record(
                job_id=job_id,
                record_id=record_id,
                organization_id=job.organization_id,
                actor_id=actor.user_id,
                field_updates=body.fields,
                mark_verified=body.mark_verified,
                exclude_from_import=body.exclude_from_import,
                human_notes=body.human_notes,
            )
        except ValueError as exc:
            raise OcrDomainError(
                str(exc), http_status=422, code="validation_error"
            ) from exc

        if updated is None:
            raise OcrDomainError(
                "Extracted record not found for this job.",
                http_status=404,
                code="record_not_found",
            )
        return updated

    def approve_job(
        self,
        *,
        job_id: str,
        body: ApproveJobRequest,
        actor: VerifiedActorContext,
    ) -> ApproveJobResponse:
        if not body.human_approved:
            raise OcrDomainError(
                "Extracted records cannot be imported automatically. "
                "Set human_approved=true after reviewing extracted records.",
                http_status=400,
                code="human_approval_required",
            )

        job = self.get_job(job_id=job_id, actor=actor)
        try:
            imported_ids, skipped_ids, purged, approved_at = (
                self._persistence.approve_job_transactionally(
                    job_id=job_id,
                    actor_id=actor.user_id,
                    duplicate_warnings_acknowledged=body.duplicate_warnings_acknowledged,
                    selected_record_ids=body.record_ids,
                    reviewer_notes=body.reviewer_notes,
                )
            )
        except PermissionError as exc:
            raise OcrDomainError(
                str(exc), http_status=409, code="duplicate_ack_required"
            ) from exc
        except ValueError as exc:
            raise OcrDomainError(
                str(exc), http_status=422, code="approval_validation_error"
            ) from exc

        log_safe_event(
            self._logger,
            logging.INFO,
            "ocr_job_approved",
            job_id=job_id,
            organization_id=job.organization_id,
            record_count=len(imported_ids),
            status=JobStatus.APPROVED.value,
        )
        return ApproveJobResponse(
            job_id=job_id,
            status=JobStatus.APPROVED,
            imported_count=len(imported_ids),
            imported_record_ids=imported_ids,
            skipped_record_ids=skipped_ids,
            document_purged=purged,
            approved_at=approved_at,
        )

    def cancel_job(
        self,
        *,
        job_id: str,
        actor: VerifiedActorContext,
    ) -> CancelJobResponse:
        job = self.get_job(job_id=job_id, actor=actor)
        try:
            purged, cancelled_at = self._persistence.cancel_job(
                job_id=job_id, actor_id=actor.user_id
            )
        except ValueError as exc:
            raise OcrDomainError(
                str(exc), http_status=409, code="cancel_conflict"
            ) from exc

        log_safe_event(
            self._logger,
            logging.INFO,
            "ocr_job_cancelled",
            job_id=job_id,
            organization_id=job.organization_id,
            status=JobStatus.CANCELLED.value,
        )
        return CancelJobResponse(
            job_id=job_id,
            status=JobStatus.CANCELLED,
            document_purged=purged,
            cancelled_at=cancelled_at,
        )

    def purge_expired_documents(self, *, actor: VerifiedActorContext) -> int:
        verified_actor = enforce_ocr_role(actor)
        if not verified_actor.is_super_admin:
            raise OcrDomainError(
                "Only super_admin can trigger global retention purge.",
                http_status=403,
                code="forbidden",
            )
        count = self._persistence.purge_expired_documents()
        log_safe_event(
            self._logger,
            logging.INFO,
            "ocr_retention_purge_completed",
            organization_id=verified_actor.organization_id,
            purged_count=count,
        )
        return count
