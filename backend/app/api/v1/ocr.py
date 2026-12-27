"""Integrated Gemini AI Document Intelligence (OCR) endpoints.

Uses the main AccessBridge JWT auth, shared organization context, and PostgreSQL
SQLAlchemy database (`ocr_jobs`, `ocr_extracted_records`, `beneficiaries`, `aid_records`).
"""

from __future__ import annotations

import logging
import uuid
from pathlib import Path
from typing import Annotated

from fastapi import APIRouter, Depends, File, Form, HTTPException, Request, UploadFile, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from ...core.config import Settings
from ...core.dependencies import (
    enforce_organization_access,
    get_db,
    get_settings,
    require_roles,
)
from ...core.logging_utils import get_safe_logger, log_safe_event
from ...models.enums import OcrJobStatus, UserRole
from ...models.ocr import OcrExtractedRecord, OcrJob
from ...models.user import User
from ...schemas.ocr import (
    ApproveJobRequest,
    ApproveJobResponse,
    CancelJobResponse,
    OcrExtractResponse,
    OcrJobRecordResponse,
    OcrJobRecordsListResponse,
    OcrJobResponse,
    RecordPatchRequest,
)
from ...services.gemini_ocr_service import DocumentExtractor, GeminiExtractionError
from ...services.ocr_workflow_service import OcrWorkflowService, validate_file_magic_bytes

router = APIRouter(tags=["Gemini OCR Document Intelligence"])

_OCR_STAFF_ROLES = (
    UserRole.SUPER_ADMIN,
    UserRole.ORGANIZATION_MANAGER,
    UserRole.SHELTER_MANAGER,
    UserRole.FIELD_WORKER,
)


def _get_extractor(request: Request) -> DocumentExtractor:
    return request.app.state.gemini_extractor


def _get_workflow(request: Request) -> OcrWorkflowService:
    return request.app.state.ocr_workflow


@router.post(
    "/ocr/extract",
    response_model=OcrExtractResponse,
    status_code=status.HTTP_201_CREATED,
)
async def extract_document(
    request: Request,
    current_user: Annotated[User, Depends(require_roles(*_OCR_STAFF_ROLES))],
    db: Session = Depends(get_db),
    cfg: Settings = Depends(get_settings),
    document: UploadFile = File(...),
    consent_confirmed: bool = Form(default=False),
    document_hint: str | None = Form(default=None),
) -> OcrExtractResponse:
    logger = get_safe_logger("accessbridge.gemini_ocr")
    ai_extractor = _get_extractor(request)
    workflow = _get_workflow(request)

    if not current_user.organization_id:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="OCR document extraction requires an account assigned to an organization.",
        )

    if cfg.ocr_require_explicit_consent and not consent_confirmed:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=(
                "Explicit operator consent is required before sending humanitarian "
                "documents to external Gemini AI processing."
            ),
        )

    mime_type = (document.content_type or "").lower().strip()
    if mime_type not in cfg.ocr_allowed_mime_types:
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
    if size_bytes > cfg.ocr_max_file_size_bytes:
        raise HTTPException(
            status_code=status.HTTP_413_CONTENT_TOO_LARGE,
            detail=(
                f"Uploaded document exceeds maximum allowed size of "
                f"{cfg.ocr_max_file_size_bytes} bytes."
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
    storage_path = workflow.save_private_upload(job_id, file_bytes)

    try:
        payload = await ai_extractor.extract_document(
            file_bytes=file_bytes,
            mime_type=mime_type,
            document_hint=document_hint,
            job_id=job_id,
            organization_id=current_user.organization_id,
        )
    except GeminiExtractionError as exc:
        workflow.purge_file(str(storage_path))
        workflow.create_failed_job(
            db,
            job_id=job_id,
            organization_id=current_user.organization_id,
            actor_user_id=current_user.id,
            actor_role=current_user.role,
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
            organization_id=current_user.organization_id,
            error_code=exc.code,
        )
        raise HTTPException(
            status_code=exc.http_status,
            detail={"code": exc.code, "message": exc.message, "job_id": job_id},
        ) from exc

    job, records = workflow.save_extraction_job(
        db,
        job_id=job_id,
        organization_id=current_user.organization_id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        file_name=safe_file_name,
        mime_type=mime_type,
        size_bytes=size_bytes,
        storage_path=storage_path,
        model_used=ai_extractor.model_name,
        consent_confirmed=consent_confirmed,
        payload=payload,
    )
    return OcrExtractResponse(job=job, extracted_records=records)


@router.get("/ocr/jobs/{job_id}", response_model=OcrJobResponse)
def get_ocr_job(
    job_id: str,
    request: Request,
    current_user: Annotated[User, Depends(require_roles(*_OCR_STAFF_ROLES))],
    db: Session = Depends(get_db),
) -> OcrJobResponse:
    job = db.get(OcrJob, job_id)
    if job is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="OCR job not found.")
    enforce_organization_access(current_user, job.organization_id)
    records = list(
        db.scalars(
            select(OcrExtractedRecord).where(OcrExtractedRecord.job_id == job_id)
        ).all()
    )
    return _get_workflow(request).to_job_response(job, records)


@router.get("/ocr/jobs/{job_id}/records", response_model=OcrJobRecordsListResponse)
def get_ocr_job_records(
    job_id: str,
    request: Request,
    current_user: Annotated[User, Depends(require_roles(*_OCR_STAFF_ROLES))],
    db: Session = Depends(get_db),
) -> OcrJobRecordsListResponse:
    job = db.get(OcrJob, job_id)
    if job is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="OCR job not found.")
    enforce_organization_access(current_user, job.organization_id)
    records = list(
        db.scalars(
            select(OcrExtractedRecord)
            .where(OcrExtractedRecord.job_id == job_id)
            .order_by(
                OcrExtractedRecord.source_page.asc(),
                OcrExtractedRecord.source_row.asc(),
                OcrExtractedRecord.record_id.asc(),
            )
        ).all()
    )
    workflow = _get_workflow(request)
    return OcrJobRecordsListResponse(
        job_id=job.job_id,
        document_type=job.document_type,  # type: ignore[arg-type]
        status=OcrJobStatus(job.status),
        records=[workflow.to_record_response(r) for r in records],
    )


@router.patch("/ocr/jobs/{job_id}/records/{record_id}", response_model=OcrJobRecordResponse)
def patch_ocr_record(
    job_id: str,
    record_id: str,
    body: RecordPatchRequest,
    request: Request,
    current_user: Annotated[User, Depends(require_roles(*_OCR_STAFF_ROLES))],
    db: Session = Depends(get_db),
) -> OcrJobRecordResponse:
    job = db.get(OcrJob, job_id)
    if job is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="OCR job not found.")
    enforce_organization_access(current_user, job.organization_id)
    if job.status != OcrJobStatus.PENDING_REVIEW.value:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail=f"Cannot edit records when job status is '{job.status}'.",
        )

    record = db.scalar(
        select(OcrExtractedRecord).where(
            OcrExtractedRecord.job_id == job_id,
            OcrExtractedRecord.record_id == record_id,
        )
    )
    if record is None:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="Extracted record not found for this job.",
        )

    try:
        return _get_workflow(request).patch_record(
            db,
            job=job,
            record=record,
            actor_user_id=current_user.id,
            actor_role=current_user.role,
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


@router.post("/ocr/jobs/{job_id}/approve", response_model=ApproveJobResponse)
def approve_ocr_job(
    job_id: str,
    body: ApproveJobRequest,
    request: Request,
    current_user: Annotated[User, Depends(require_roles(*_OCR_STAFF_ROLES))],
    db: Session = Depends(get_db),
) -> ApproveJobResponse:
    if not body.human_approved:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=(
                "Extracted records cannot be imported automatically. "
                "Set human_approved=true after reviewing extracted records."
            ),
        )

    job = db.get(OcrJob, job_id)
    if job is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="OCR job not found.")
    enforce_organization_access(current_user, job.organization_id)

    try:
        imported_ids, skipped_ids, purged, approved_at = _get_workflow(
            request
        ).approve_job_transactionally(
            db,
            job=job,
            actor_user_id=current_user.id,
            actor_role=current_user.role,
            duplicate_warnings_acknowledged=body.duplicate_warnings_acknowledged,
            selected_record_ids=body.record_ids,
            reviewer_notes=body.reviewer_notes,
        )
    except PermissionError as exc:
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail=str(exc)) from exc
    except ValueError as exc:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            detail=str(exc),
        ) from exc

    return ApproveJobResponse(
        job_id=job_id,
        status=OcrJobStatus.APPROVED,
        imported_count=len(imported_ids),
        imported_record_ids=imported_ids,
        skipped_record_ids=skipped_ids,
        document_purged=purged,
        approved_at=approved_at,
    )


@router.post("/ocr/jobs/{job_id}/cancel", response_model=CancelJobResponse)
def cancel_ocr_job(
    job_id: str,
    request: Request,
    current_user: Annotated[User, Depends(require_roles(*_OCR_STAFF_ROLES))],
    db: Session = Depends(get_db),
) -> CancelJobResponse:
    job = db.get(OcrJob, job_id)
    if job is None:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="OCR job not found.")
    enforce_organization_access(current_user, job.organization_id)

    try:
        purged, cancelled_at = _get_workflow(request).cancel_job(
            db,
            job=job,
            actor_user_id=current_user.id,
            actor_role=current_user.role,
        )
    except ValueError as exc:
        raise HTTPException(status_code=status.HTTP_409_CONFLICT, detail=str(exc)) from exc

    return CancelJobResponse(
        job_id=job_id,
        status=OcrJobStatus.CANCELLED,
        document_purged=purged,
        cancelled_at=cancelled_at,
    )


@router.post("/ocr/retention/purge")
def purge_expired_ocr_documents(
    request: Request,
    current_user: Annotated[User, Depends(require_roles(UserRole.SUPER_ADMIN))],
    db: Session = Depends(get_db),
) -> dict[str, int]:
    count = _get_workflow(request).purge_expired_documents(db)
    logger = get_safe_logger("accessbridge.gemini_ocr")
    log_safe_event(
        logger,
        logging.INFO,
        "ocr_retention_purge_completed",
        organization_id=current_user.organization_id,
        purged_count=count,
    )
    return {"purged_documents": count}
