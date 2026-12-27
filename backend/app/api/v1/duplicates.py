"""Duplicate detection and human-review resolution endpoints (never auto-merges)."""

from __future__ import annotations

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ...core.audit import write_audit_log
from ...core.dependencies import (
    enforce_organization_access,
    get_db,
    require_roles,
)
from ...core.exceptions import AppError
from ...core.security import utc_now
from ...models.enums import DuplicateWarningStatus, UserRole
from ...models.operations import DuplicateWarningRecord
from ...models.user import User
from ...schemas.common import PaginatedResponse
from ...schemas.ocr import ExtractedRecordFields, OcrDuplicateWarningSchema
from ...schemas.operations import (
    DuplicateCheckRequest,
    DuplicateReviewRequest,
    DuplicateWarningResponse,
)
from ...services.duplicate_service import (
    detect_duplicates_for_record,
    load_org_comparison_records,
)

router = APIRouter(tags=["Duplicate Detection"])


@router.get("/duplicates/warnings", response_model=PaginatedResponse[DuplicateWarningResponse])
def list_duplicate_warnings(
    status_filter: DuplicateWarningStatus | None = Query(default=None, alias="status"),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    current_user: User = Depends(
        require_roles(
            UserRole.SUPER_ADMIN,
            UserRole.SHELTER_MANAGER,
            UserRole.ORGANIZATION_MANAGER,
            UserRole.FIELD_WORKER,
        )
    ),
    db: Session = Depends(get_db),
) -> PaginatedResponse[DuplicateWarningResponse]:
    stmt = select(DuplicateWarningRecord)
    if current_user.role != UserRole.SUPER_ADMIN.value:
        if current_user.organization_id:
            stmt = stmt.where(
                DuplicateWarningRecord.organization_id == current_user.organization_id
            )
        else:
            return PaginatedResponse(items=[], total=0, limit=limit, offset=offset)
    if status_filter is not None:
        stmt = stmt.where(DuplicateWarningRecord.status == status_filter.value)

    total = db.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    rows = db.scalars(
        stmt.order_by(DuplicateWarningRecord.created_at.desc()).offset(offset).limit(limit)
    ).all()
    return PaginatedResponse(
        items=[DuplicateWarningResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.post("/duplicates/check", response_model=list[OcrDuplicateWarningSchema])
def check_duplicates(
    payload: DuplicateCheckRequest,
    current_user: User = Depends(
        require_roles(
            UserRole.SUPER_ADMIN,
            UserRole.SHELTER_MANAGER,
            UserRole.ORGANIZATION_MANAGER,
            UserRole.FIELD_WORKER,
        )
    ),
    db: Session = Depends(get_db),
) -> list[OcrDuplicateWarningSchema]:
    org_id = None if current_user.role == UserRole.SUPER_ADMIN.value else current_user.organization_id
    if org_id is None and current_user.role != UserRole.SUPER_ADMIN.value:
        raise AppError("Organization assignment required.", status_code=403, code="organization_access_denied")
    existing = load_org_comparison_records(db, organization_id=org_id)
    candidate = ExtractedRecordFields(
        full_name=payload.full_name,
        beneficiary_reference=payload.beneficiary_reference,
        phone_number=payload.phone_number,
        shelter=payload.shelter,
        family_size=payload.family_size,
        aid_category=payload.aid_category,
        aid_delivery_date=payload.aid_delivery_date,
    )
    return detect_duplicates_for_record(candidate, existing)


@router.post("/duplicates/warnings/{warning_id}/review", response_model=DuplicateWarningResponse)
@router.post("/shelter-manager/duplicates/{warning_id}/resolve", response_model=DuplicateWarningResponse)
def review_duplicate_warning(
    warning_id: str,
    payload: DuplicateReviewRequest,
    current_user: User = Depends(
        require_roles(
            UserRole.SUPER_ADMIN,
            UserRole.SHELTER_MANAGER,
            UserRole.ORGANIZATION_MANAGER,
        )
    ),
    db: Session = Depends(get_db),
) -> DuplicateWarningResponse:
    warning = db.get(DuplicateWarningRecord, warning_id)
    if warning is None:
        raise AppError(
            "Duplicate warning not found.",
            status_code=status.HTTP_404_NOT_FOUND,
            code="not_found",
        )
    enforce_organization_access(current_user, warning.organization_id)
    warning.status = payload.status.value
    warning.review_notes = payload.review_notes
    warning.reviewed_by_user_id = current_user.id
    warning.reviewed_at = utc_now()

    write_audit_log(
        db,
        action="duplicate_warning_reviewed",
        entity_type="duplicate_warning",
        entity_id=warning.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=warning.organization_id,
        metadata={"status": warning.status},
    )
    db.commit()
    db.refresh(warning)
    return DuplicateWarningResponse.model_validate(warning)
