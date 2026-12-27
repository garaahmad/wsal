"""Mountable FastAPI APIRouter for the primary AccessBridge backend.

HTTP routing is strictly decoupled from [GeminiOcrService]. Mount directly into
the primary AccessBridge backend with the main backend's verified auth dependency:

    app.include_router(
        create_ocr_router(
            service=gemini_ocr_service,
            auth_dependency=adapt_primary_auth_dependency(get_current_user),
        )
    )
"""

from typing import Annotated, Callable

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile, status

from .auth import VerifiedActorContext
from .schemas import (
    ApproveJobRequest,
    ApproveJobResponse,
    CancelJobResponse,
    OcrExtractResponse,
    OcrJobRecordResponse,
    OcrJobRecordsListResponse,
    OcrJobResponse,
    RecordPatchRequest,
)
from .service import GeminiOcrService, OcrDomainError


def _raise_http(exc: OcrDomainError) -> None:
    raise HTTPException(
        status_code=exc.http_status,
        detail=exc.details if exc.details is not None else exc.message,
    ) from exc


def create_ocr_router(
    *,
    service: GeminiOcrService,
    auth_dependency: Callable[..., VerifiedActorContext],
    prefix: str = "/api/v1/ocr",
) -> APIRouter:
    router = APIRouter(prefix=prefix, tags=["gemini-ocr"])

    @router.post(
        "/extract",
        response_model=OcrExtractResponse,
        status_code=status.HTTP_201_CREATED,
    )
    async def extract_document(
        auth: Annotated[VerifiedActorContext, Depends(auth_dependency)],
        document: UploadFile = File(...),
        consent_confirmed: bool = Form(default=False),
        document_hint: str | None = Form(default=None),
    ) -> OcrExtractResponse:
        file_bytes = await document.read()
        try:
            return await service.extract_document(
                actor=auth,
                file_name=document.filename or "upload.bin",
                mime_type=document.content_type or "",
                file_bytes=file_bytes,
                consent_confirmed=consent_confirmed,
                document_hint=document_hint,
            )
        except OcrDomainError as exc:
            _raise_http(exc)
            raise  # unreachable

    @router.get("/jobs/{job_id}", response_model=OcrJobResponse)
    async def get_ocr_job(
        job_id: str,
        auth: Annotated[VerifiedActorContext, Depends(auth_dependency)],
    ) -> OcrJobResponse:
        try:
            return service.get_job(job_id=job_id, actor=auth)
        except OcrDomainError as exc:
            _raise_http(exc)
            raise

    @router.get(
        "/jobs/{job_id}/records",
        response_model=OcrJobRecordsListResponse,
    )
    async def get_ocr_job_records(
        job_id: str,
        auth: Annotated[VerifiedActorContext, Depends(auth_dependency)],
    ) -> OcrJobRecordsListResponse:
        try:
            return service.get_job_records(job_id=job_id, actor=auth)
        except OcrDomainError as exc:
            _raise_http(exc)
            raise

    @router.patch(
        "/jobs/{job_id}/records/{record_id}",
        response_model=OcrJobRecordResponse,
    )
    async def patch_ocr_record(
        job_id: str,
        record_id: str,
        body: RecordPatchRequest,
        auth: Annotated[VerifiedActorContext, Depends(auth_dependency)],
    ) -> OcrJobRecordResponse:
        try:
            return service.patch_record(
                job_id=job_id,
                record_id=record_id,
                body=body,
                actor=auth,
            )
        except OcrDomainError as exc:
            _raise_http(exc)
            raise

    @router.post(
        "/jobs/{job_id}/approve",
        response_model=ApproveJobResponse,
    )
    async def approve_ocr_job(
        job_id: str,
        body: ApproveJobRequest,
        auth: Annotated[VerifiedActorContext, Depends(auth_dependency)],
    ) -> ApproveJobResponse:
        try:
            return service.approve_job(job_id=job_id, body=body, actor=auth)
        except OcrDomainError as exc:
            _raise_http(exc)
            raise

    @router.post(
        "/jobs/{job_id}/cancel",
        response_model=CancelJobResponse,
    )
    async def cancel_ocr_job(
        job_id: str,
        auth: Annotated[VerifiedActorContext, Depends(auth_dependency)],
    ) -> CancelJobResponse:
        try:
            return service.cancel_job(job_id=job_id, actor=auth)
        except OcrDomainError as exc:
            _raise_http(exc)
            raise

    @router.post("/retention/purge")
    async def purge_expired(
        auth: Annotated[VerifiedActorContext, Depends(auth_dependency)],
    ) -> dict[str, int]:
        try:
            count = service.purge_expired_documents(actor=auth)
            return {"purged_documents": count}
        except OcrDomainError as exc:
            _raise_http(exc)
            raise

    return router
