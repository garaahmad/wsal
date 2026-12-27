"""Aid distribution endpoints with rolling duplicate-aid guard and transactional audit."""

from __future__ import annotations

import uuid
from datetime import date, timedelta

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ...core.audit import write_audit_log
from ...core.dependencies import (
    enforce_organization_access,
    get_current_user,
    get_db,
    require_roles,
)
from ...core.exceptions import AppError
from ...core.security import generate_reference_code, utc_now
from ...models.beneficiary import Beneficiary
from ...models.enums import DuplicateReason, NeedStatus, UserRole
from ...models.operations import AidRecord, DuplicateWarningRecord, Need, ServiceRequest
from ...models.organization import Shelter
from ...models.user import User
from ...schemas.common import PaginatedResponse
from ...schemas.operations import AidRecordCreateRequest, AidRecordResponse

router = APIRouter(tags=["Aid Distribution"])


@router.get("/aid-distributions", response_model=PaginatedResponse[AidRecordResponse])
@router.get("/aid-records", response_model=PaginatedResponse[AidRecordResponse])
def list_aid_records(
    beneficiary_id: str | None = None,
    aid_category: str | None = None,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> PaginatedResponse[AidRecordResponse]:
    stmt = select(AidRecord)
    if current_user.role == UserRole.BENEFICIARY.value:
        ben_ids = list(
            db.scalars(select(Beneficiary.id).where(Beneficiary.user_id == current_user.id)).all()
        )
        if not ben_ids:
            return PaginatedResponse(items=[], total=0, limit=limit, offset=offset)
        stmt = stmt.where(AidRecord.beneficiary_id.in_(ben_ids))
    elif current_user.role != UserRole.SUPER_ADMIN.value:
        if current_user.organization_id:
            stmt = stmt.where(AidRecord.organization_id == current_user.organization_id)
        else:
            return PaginatedResponse(items=[], total=0, limit=limit, offset=offset)

    if beneficiary_id:
        stmt = stmt.where(AidRecord.beneficiary_id == beneficiary_id)
    if aid_category:
        stmt = stmt.where(AidRecord.aid_category == aid_category.strip().lower())

    total = db.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    rows = db.scalars(
        stmt.order_by(AidRecord.delivery_date.desc(), AidRecord.created_at.desc())
        .offset(offset)
        .limit(limit)
    ).all()
    return PaginatedResponse(
        items=[AidRecordResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.post(
    "/aid-distributions",
    response_model=AidRecordResponse,
    status_code=status.HTTP_201_CREATED,
)
@router.post(
    "/aid-records",
    response_model=AidRecordResponse,
    status_code=status.HTTP_201_CREATED,
)
def record_aid_distribution(
    payload: AidRecordCreateRequest,
    current_user: User = Depends(
        require_roles(
            UserRole.SUPER_ADMIN,
            UserRole.ORGANIZATION_MANAGER,
            UserRole.SHELTER_MANAGER,
            UserRole.FIELD_WORKER,
        )
    ),
    db: Session = Depends(get_db),
) -> AidRecordResponse:
    beneficiary = db.scalar(select(Beneficiary).where(Beneficiary.id == payload.beneficiary_id).with_for_update())
    if beneficiary is None:
        raise AppError(
            "Beneficiary not found.",
            status_code=status.HTTP_404_NOT_FOUND,
            code="beneficiary_not_found",
        )

    org_id = current_user.organization_id or beneficiary.organization_id
    if not org_id:
        raise AppError(
            "An organization is required to log aid distributions.",
            status_code=status.HTTP_400_BAD_REQUEST,
            code="organization_required",
        )
    enforce_organization_access(current_user, beneficiary.organization_id)

    for model, resource_id in ((Need, payload.need_id), (ServiceRequest, payload.service_request_id)):
        if resource_id:
            resource = db.get(model, resource_id)
            if resource is None or resource.beneficiary_id != beneficiary.id:
                raise AppError("Linked resource must belong to the beneficiary.", status_code=422)
            enforce_organization_access(current_user, resource.organization_id)
    if payload.shelter_id:
        shelter = db.get(Shelter, payload.shelter_id)
        if shelter is None or shelter.organization_id != org_id:
            raise AppError("Shelter must belong to the aid organization.", status_code=422)

    delivery_date = payload.delivery_date or date.today()
    normalized_category = payload.aid_category.strip().lower()
    window_start = delivery_date - timedelta(days=14)
    window_end = delivery_date + timedelta(days=14)

    recent_duplicate = db.scalar(
        select(AidRecord).where(
            AidRecord.beneficiary_id == beneficiary.id,
            AidRecord.aid_category == normalized_category,
            AidRecord.delivery_date >= window_start,
            AidRecord.delivery_date <= window_end,
        )
    )
    if recent_duplicate is not None and not payload.duplicate_override_acknowledged:
        warning = DuplicateWarningRecord(
            id=f"dup-{uuid.uuid4().hex[:12]}",
            organization_id=org_id,
            entity_type="aid_record",
            source_entity_id=beneficiary.id,
            matched_entity_id=recent_duplicate.id,
            reason=DuplicateReason.POTENTIAL_DUPLICATE_AID.value,
            matched_fields=["beneficiary_id", "aid_category", "delivery_date"],
            match_score=0.98,
            summary=(
                f"Beneficiary already received '{normalized_category}' on "
                f"{recent_duplicate.delivery_date.isoformat()} (within 14-day window)."
            ),
        )
        db.add(warning)
        db.commit()
        raise AppError(
            "Potential duplicate aid delivery detected within 14 days. "
            "Review warning and set duplicate_override_acknowledged=true if intentional.",
            status_code=status.HTTP_409_CONFLICT,
            code="duplicate_aid_detected",
            detail={
                "code": "duplicate_aid_detected",
                "message": "Potential duplicate aid delivery detected within 14 days.",
                "existing_aid_record_id": recent_duplicate.id,
                "warning_id": warning.id,
            },
        )

    aid_record = AidRecord(
        id=f"aid-{uuid.uuid4().hex[:14]}",
        reference_code=generate_reference_code("AID"),
        beneficiary_id=beneficiary.id,
        organization_id=org_id,
        shelter_id=payload.shelter_id or beneficiary.shelter_id,
        need_id=payload.need_id,
        service_request_id=payload.service_request_id,
        aid_category=normalized_category,
        quantity=payload.quantity,
        unit=payload.unit.strip(),
        delivery_date=delivery_date,
        notes=payload.notes,
        delivered_by_user_id=current_user.id,
        duplicate_override_acknowledged=payload.duplicate_override_acknowledged,
    )
    db.add(aid_record)

    if payload.need_id:
        need = db.get(Need, payload.need_id)
        if need is not None:
            need.status = NeedStatus.FULFILLED.value
            need.updated_at = utc_now()

    write_audit_log(
        db,
        action="aid_distributed",
        entity_type="aid_record",
        entity_id=aid_record.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=org_id,
        metadata={
            "aid_category": normalized_category,
            "quantity": payload.quantity,
            "duplicate_override": payload.duplicate_override_acknowledged,
        },
    )
    db.commit()
    db.refresh(aid_record)
    return AidRecordResponse.model_validate(aid_record)
