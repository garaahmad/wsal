"""Confidential and strictly anonymous complaint endpoints + AI complaint formatter."""

from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Request, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from ...core.audit import write_audit_log
from ...core.dependencies import get_current_user, get_db
from ...core.exceptions import AppError
from ...core.security import generate_reference_code
from ...models.enums import ComplaintStatus
from ...models.support import Complaint
from ...models.user import User
from ...schemas.support import (
    AiComplaintFormatRequest,
    AiComplaintFormatResponse,
    AnonymousComplaintCreateRequest,
    ComplaintTrackResponse,
    ConfidentialComplaintCreateRequest,
)
from ...services.gemini_ocr_service import GeminiExtractionError, GoogleGeminiDocumentExtractor

router = APIRouter(tags=["Confidential Complaints"])


@router.post(
    "/complaints/anonymous",
    response_model=ComplaintTrackResponse,
    status_code=status.HTTP_201_CREATED,
)
def submit_anonymous_complaint(
    payload: AnonymousComplaintCreateRequest,
    db: Session = Depends(get_db),
) -> ComplaintTrackResponse:
    """Accepts strictly anonymous complaints WITHOUT Bearer auth or user attribution."""
    tracking_ref = generate_reference_code("CMP")
    complaint = Complaint(
        id=f"cmp-{uuid.uuid4().hex[:14]}",
        tracking_reference=tracking_ref,
        organization_id=payload.organization_id,
        shelter_id=payload.shelter_id,
        submitted_by_user_id=None,  # Strictly unattributed
        is_anonymous=True,
        is_confidential=True,
        category=payload.category.value,
        subject=payload.subject.strip(),
        description=payload.description.strip(),
        formatted_summary=payload.formatted_summary,
        status=ComplaintStatus.SUBMITTED.value,
    )
    db.add(complaint)
    write_audit_log(
        db,
        action="anonymous_complaint_submitted",
        entity_type="complaint",
        entity_id=complaint.id,
        actor_user_id=None,
        actor_role="anonymous",
        organization_id=None,
        metadata={"category": complaint.category},
    )
    db.commit()
    db.refresh(complaint)
    return ComplaintTrackResponse(
        tracking_reference=complaint.tracking_reference,
        category=payload.category,
        status=ComplaintStatus(complaint.status),
        resolution_summary=complaint.resolution_summary,
        created_at=complaint.created_at,
        updated_at=complaint.updated_at,
    )


@router.get("/complaints/track/{tracking_reference}", response_model=ComplaintTrackResponse)
def track_complaint(
    tracking_reference: str,
    db: Session = Depends(get_db),
) -> ComplaintTrackResponse:
    """Public status tracker exposing zero submitter identity or confidential narrative."""
    complaint = db.scalar(
        select(Complaint).where(Complaint.tracking_reference == tracking_reference.strip())
    )
    if complaint is None:
        raise AppError(
            "Complaint tracking reference not found.",
            status_code=status.HTTP_404_NOT_FOUND,
            code="complaint_not_found",
        )
    return ComplaintTrackResponse(
        tracking_reference=complaint.tracking_reference,
        category=complaint.category,  # type: ignore[arg-type]
        status=ComplaintStatus(complaint.status),
        resolution_summary=complaint.resolution_summary,
        created_at=complaint.created_at,
        updated_at=complaint.updated_at,
    )


@router.post(
    "/complaints",
    response_model=ComplaintTrackResponse,
    status_code=status.HTTP_201_CREATED,
)
def submit_confidential_complaint(
    payload: ConfidentialComplaintCreateRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ComplaintTrackResponse:
    tracking_ref = generate_reference_code("CMP")
    complaint = Complaint(
        id=f"cmp-{uuid.uuid4().hex[:14]}",
        tracking_reference=tracking_ref,
        organization_id=payload.organization_id or current_user.organization_id,
        shelter_id=payload.shelter_id or current_user.shelter_id,
        submitted_by_user_id=None if payload.is_anonymous else current_user.id,
        is_anonymous=payload.is_anonymous,
        is_confidential=True,
        category=payload.category.value,
        subject=payload.subject.strip(),
        description=payload.description.strip(),
        formatted_summary=payload.formatted_summary,
        status=ComplaintStatus.SUBMITTED.value,
    )
    db.add(complaint)
    write_audit_log(
        db,
        action="confidential_complaint_submitted",
        entity_type="complaint",
        entity_id=complaint.id,
        actor_user_id=None if payload.is_anonymous else current_user.id,
        actor_role="anonymous" if payload.is_anonymous else current_user.role,
        organization_id=None,
        metadata={"category": complaint.category, "is_anonymous": payload.is_anonymous},
    )
    db.commit()
    db.refresh(complaint)
    return ComplaintTrackResponse(
        tracking_reference=complaint.tracking_reference,
        category=payload.category,
        status=ComplaintStatus(complaint.status),
        resolution_summary=complaint.resolution_summary,
        created_at=complaint.created_at,
        updated_at=complaint.updated_at,
    )


@router.get("/complaints/mine", response_model=list[ComplaintTrackResponse])
def list_my_complaints(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[ComplaintTrackResponse]:
    rows = db.scalars(
        select(Complaint)
        .where(
            Complaint.submitted_by_user_id == current_user.id,
            Complaint.is_anonymous.is_(False),
        )
        .order_by(Complaint.created_at.desc())
    ).all()
    return [
        ComplaintTrackResponse(
            tracking_reference=r.tracking_reference,
            category=r.category,  # type: ignore[arg-type]
            status=ComplaintStatus(r.status),
            resolution_summary=r.resolution_summary,
            created_at=r.created_at,
            updated_at=r.updated_at,
        )
        for r in rows
    ]


@router.post("/ai/complaints/format", response_model=AiComplaintFormatResponse)
async def format_complaint_draft(
    payload: AiComplaintFormatRequest,
    request: Request,
    _current_user: User = Depends(get_current_user),
) -> AiComplaintFormatResponse:
    extractor = request.app.state.gemini_extractor
    if not isinstance(extractor, GoogleGeminiDocumentExtractor):
        # Allow injected stub extractors to fall back cleanly to deterministic formatter
        helper = GoogleGeminiDocumentExtractor(request.app.state.settings)
        category, subject, description, ai_assisted, model_used = await helper.format_complaint(
            raw_text=payload.raw_text,
            language=payload.language,
            category_hint=payload.category_hint,
        )
    else:
        try:
            category, subject, description, ai_assisted, model_used = (
                await extractor.format_complaint(
                    raw_text=payload.raw_text,
                    language=payload.language,
                    category_hint=payload.category_hint,
                )
            )
        except GeminiExtractionError as exc:
            raise AppError(
                exc.message,
                status_code=exc.http_status,
                code=exc.code,
            ) from exc

    return AiComplaintFormatResponse(
        suggested_category=category,
        formatted_subject=subject,
        formatted_description=description,
        ai_assisted=ai_assisted,
        model_used=model_used,
        review_required=True,
    )
