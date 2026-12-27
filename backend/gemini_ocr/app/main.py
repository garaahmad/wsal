"""FastAPI application for AccessBridge Gemini AI Document Intelligence.

Endpoints:
- POST   /api/v1/ocr/extract
- GET    /api/v1/ocr/jobs/{job_id}
- GET    /api/v1/ocr/jobs/{job_id}/records
- PATCH  /api/v1/ocr/jobs/{job_id}/records/{record_id}
- POST   /api/v1/ocr/jobs/{job_id}/approve
- POST   /api/v1/ocr/jobs/{job_id}/cancel
"""

import logging
import uuid
from pathlib import Path
from typing import Annotated

from fastapi import Depends, FastAPI, File, Form, HTTPException, UploadFile, status

from .auth import AuthContext, build_auth_dependency, enforce_organization_access
from .config import Settings
from .gemini_client import (
    DocumentExtractor,
    GeminiExtractionError,
    GoogleGeminiDocumentExtractor,
)
from .logging_utils import get_safe_logger, log_safe_event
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
from .storage import OcrStorageRepository, validate_file_magic_bytes


def create_app(
    *,
    settings: Settings | None = None,
    extractor: DocumentExtractor | None = None,
    storage: OcrStorageRepository | None = None,
) -> FastAPI:
    cfg = settings or Settings.from_env()
    logger = get_safe_logger()
    repo = storage or OcrStorageRepository(cfg)
    ai_extractor: DocumentExtractor = extractor or GoogleGeminiDocumentExtractor(
        cfg, logger=logger
    )
    require_auth = build_auth_dependency(cfg)

    app = FastAPI(
        title="AccessBridge Gemini AI Document Intelligence API",
        version="1.0.0",
    )

    @app.get("/health")
    async def health() -> dict[str, str]:
        return {
            "status": "ok",
            "model": ai_extractor.model_name,
        }

    @app.post(
        "/api/v1/ocr/extract",
        response_model=OcrExtractResponse,
        status_code=status.HTTP_201_CREATED,
    )
    async def extract_document(
        auth: Annotated[AuthContext, Depends(require_auth)],
        document: UploadFile = File(...),
        consent_confirmed: bool = Form(default=False),
        document_hint: str | None = Form(default=None),
    ) -> OcrExtractResponse:
        if cfg.require_explicit_consent and not consent_confirmed:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=(
                    "Explicit operator consent is required before sending humanitarian "
                    "documents to external Gemini AI processing."
                ),
            )

        mime_type = (document.content_type or "").lower().strip()
        if mime_type not in cfg.allowed_mime_types:
            raise HTTPException(
                status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
                detail=(
                    f"Unsupported document MIME type '{mime_type}'. "
                    "Allowed types: JPEG, PNG, WEBP, HEIC, HEIF, PDF."
                ),
            )

        file_bytes = await document.read()
        size_bytes = len(file_bytes)
        if size_bytes == 0:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Uploaded document is empty.",
            )
        if size_bytes > cfg.max_file_size_bytes:
            raise HTTPException(
                status_code=status.HTTP_413_CONTENT_TOO_LARGE,
                detail=(
                    f"Uploaded document exceeds maximum allowed size of "
                    f"{cfg.max_file_size_bytes} bytes."
                ),
            )
        if not validate_file_magic_bytes(file_bytes, mime_type):
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=(
                    "Uploaded file content does not match its declared MIME type "
                    "or appears corrupted."
                ),
            )

        safe_file_name = Path(document.filename or "upload.bin").name
        job_id = f"job-{uuid.uuid4().hex[:16]}"
        storage_path = repo.save_private_upload(job_id, file_bytes)

        try:
            payload = await ai_extractor.extract_document(
                file_bytes=file_bytes,
                mime_type=mime_type,
                document_hint=document_hint,
                job_id=job_id,
                organization_id=auth.organization_id,
            )
        except GeminiExtractionError as exc:
            repo.purge_file(str(storage_path))
            repo.create_failed_job(
                job_id=job_id,
                organization_id=auth.organization_id,
                created_by=auth.user_id,
                file_name=safe_file_name,
                mime_type=mime_type,
                size_bytes=size_bytes,
                model_used=ai_extractor.model_name,
                consent_confirmed=consent_confirmed,
                error_code=exc.code,
                error_message=exc.message,
            )
            log_safe_event(
                logger,
                logging.ERROR,
                "ocr_extract_failed",
                job_id=job_id,
                organization_id=auth.organization_id,
                error_code=exc.code,
            )
            raise HTTPException(
                status_code=exc.http_status,
                detail={"code": exc.code, "message": exc.message, "job_id": job_id},
            ) from exc

        job, records = repo.save_extraction_job(
            job_id=job_id,
            organization_id=auth.organization_id,
            created_by=auth.user_id,
            file_name=safe_file_name,
            mime_type=mime_type,
            size_bytes=size_bytes,
            storage_path=storage_path,
            model_used=ai_extractor.model_name,
            consent_confirmed=consent_confirmed,
            payload=payload,
        )
        return OcrExtractResponse(job=job, extracted_records=records)

    @app.get("/api/v1/ocr/jobs/{job_id}", response_model=OcrJobResponse)
    async def get_ocr_job(
        job_id: str,
        auth: Annotated[AuthContext, Depends(require_auth)],
    ) -> OcrJobResponse:
        job = repo.get_job(job_id)
        if job is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="OCR job not found.",
            )
        enforce_organization_access(auth, job.organization_id)
        return job

    @app.get(
        "/api/v1/ocr/jobs/{job_id}/records",
        response_model=OcrJobRecordsListResponse,
    )
    async def get_ocr_job_records(
        job_id: str,
        auth: Annotated[AuthContext, Depends(require_auth)],
    ) -> OcrJobRecordsListResponse:
        job = repo.get_job(job_id)
        if job is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="OCR job not found.",
            )
        enforce_organization_access(auth, job.organization_id)
        records = repo.get_job_records(job_id)
        return OcrJobRecordsListResponse(
            job_id=job.job_id,
            document_type=job.document_type,
            status=job.status,
            records=records,
        )

    @app.patch(
        "/api/v1/ocr/jobs/{job_id}/records/{record_id}",
        response_model=OcrJobRecordResponse,
    )
    async def patch_ocr_record(
        job_id: str,
        record_id: str,
        body: RecordPatchRequest,
        auth: Annotated[AuthContext, Depends(require_auth)],
    ) -> OcrJobRecordResponse:
        job = repo.get_job(job_id)
        if job is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="OCR job not found.",
            )
        enforce_organization_access(auth, job.organization_id)
        if job.status != JobStatus.PENDING_REVIEW:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=f"Cannot edit records when job status is '{job.status.value}'.",
            )

        try:
            updated = repo.patch_record(
                job_id=job_id,
                record_id=record_id,
                organization_id=job.organization_id,
                actor_id=auth.user_id,
                field_updates=body.fields,
                mark_verified=body.mark_verified,
                exclude_from_import=body.exclude_from_import,
                human_notes=body.human_notes,
            )
        except ValueError as exc:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail=str(exc),
            ) from exc

        if updated is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Extracted record not found for this job.",
            )
        return updated

    @app.post(
        "/api/v1/ocr/jobs/{job_id}/approve",
        response_model=ApproveJobResponse,
    )
    async def approve_ocr_job(
        job_id: str,
        body: ApproveJobRequest,
        auth: Annotated[AuthContext, Depends(require_auth)],
    ) -> ApproveJobResponse:
        if not body.human_approved:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=(
                    "Extracted records cannot be imported automatically. "
                    "Set human_approved=true after reviewing extracted records."
                ),
            )

        job = repo.get_job(job_id)
        if job is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="OCR job not found.",
            )
        enforce_organization_access(auth, job.organization_id)

        try:
            imported_ids, skipped_ids, purged, approved_at = (
                repo.approve_job_transactionally(
                    job_id=job_id,
                    actor_id=auth.user_id,
                    duplicate_warnings_acknowledged=body.duplicate_warnings_acknowledged,
                    selected_record_ids=body.record_ids,
                    reviewer_notes=body.reviewer_notes,
                )
            )
        except PermissionError as exc:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=str(exc),
            ) from exc
        except ValueError as exc:
            raise HTTPException(
                status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
                detail=str(exc),
            ) from exc

        log_safe_event(
            logger,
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

    @app.post(
        "/api/v1/ocr/jobs/{job_id}/cancel",
        response_model=CancelJobResponse,
    )
    async def cancel_ocr_job(
        job_id: str,
        auth: Annotated[AuthContext, Depends(require_auth)],
    ) -> CancelJobResponse:
        job = repo.get_job(job_id)
        if job is None:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="OCR job not found.",
            )
        enforce_organization_access(auth, job.organization_id)

        try:
            purged, cancelled_at = repo.cancel_job(
                job_id=job_id, actor_id=auth.user_id
            )
        except ValueError as exc:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail=str(exc),
            ) from exc

        log_safe_event(
            logger,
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

    @app.post("/api/v1/ocr/retention/purge")
    async def purge_expired(
        auth: Annotated[AuthContext, Depends(require_auth)],
    ) -> dict[str, int]:
        if not auth.is_super_admin:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Only super_admin can trigger global retention purge.",
            )
        count = repo.purge_expired_documents()
        log_safe_event(
            logger,
            logging.INFO,
            "ocr_retention_purge_completed",
            organization_id=auth.organization_id,
            purged_count=count,
        )
        return {"purged_documents": count}

    return app


app = create_app()
