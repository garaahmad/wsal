"""Inter-organization referral workflow endpoints."""

from __future__ import annotations

import uuid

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
from ...core.security import generate_reference_code, utc_now
from ...models.beneficiary import Beneficiary
from ...models.enums import ReferralStatus, UserRole
from ...models.organization import Organization
from ...models.support import Referral
from ...models.user import User
from ...schemas.common import PaginatedResponse
from ...schemas.support import (
    ReferralCreateRequest,
    ReferralResponse,
    ReferralStatusUpdateRequest,
)

router = APIRouter(tags=["Referrals"])


@router.get("/referrals", response_model=PaginatedResponse[ReferralResponse])
def list_referrals(
    status_filter: ReferralStatus | None = Query(default=None, alias="status"),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    current_user: User = Depends(
        require_roles(
            UserRole.SUPER_ADMIN,
            UserRole.ORGANIZATION_MANAGER,
            UserRole.SHELTER_MANAGER,
            UserRole.FIELD_WORKER,
        )
    ),
    db: Session = Depends(get_db),
) -> PaginatedResponse[ReferralResponse]:
    stmt = select(Referral)
    if current_user.role != UserRole.SUPER_ADMIN.value:
        if current_user.organization_id:
            stmt = stmt.where(
                (Referral.from_organization_id == current_user.organization_id)
                | (Referral.to_organization_id == current_user.organization_id)
            )
        else:
            return PaginatedResponse(items=[], total=0, limit=limit, offset=offset)
    if status_filter is not None:
        stmt = stmt.where(Referral.status == status_filter.value)

    total = db.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    rows = db.scalars(
        stmt.order_by(Referral.created_at.desc()).offset(offset).limit(limit)
    ).all()
    return PaginatedResponse(
        items=[ReferralResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.post(
    "/referrals",
    response_model=ReferralResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_referral(
    payload: ReferralCreateRequest,
    current_user: User = Depends(
        require_roles(
            UserRole.SUPER_ADMIN,
            UserRole.ORGANIZATION_MANAGER,
            UserRole.SHELTER_MANAGER,
            UserRole.FIELD_WORKER,
        )
    ),
    db: Session = Depends(get_db),
) -> ReferralResponse:
    ben = db.get(Beneficiary, payload.beneficiary_id)
    if ben is None:
        raise AppError("Beneficiary not found.", status_code=status.HTTP_404_NOT_FOUND, code="not_found")
    enforce_organization_access(current_user, ben.organization_id)

    target_org = db.get(Organization, payload.to_organization_id)
    if target_org is None:
        raise AppError(
            "Target organization not found.",
            status_code=status.HTTP_404_NOT_FOUND,
            code="organization_not_found",
        )

    referral = Referral(
        id=f"ref-{uuid.uuid4().hex[:14]}",
        reference_code=generate_reference_code("REF"),
        beneficiary_id=ben.id,
        from_organization_id=current_user.organization_id or ben.organization_id,
        to_organization_id=target_org.id,
        need_id=payload.need_id,
        service_request_id=payload.service_request_id,
        reason=payload.reason.strip(),
        urgency=payload.urgency.value,
        status=ReferralStatus.PENDING.value,
        created_by_user_id=current_user.id,
    )
    db.add(referral)
    write_audit_log(
        db,
        action="referral_created",
        entity_type="referral",
        entity_id=referral.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=referral.from_organization_id,
        metadata={"to_organization_id": target_org.id},
    )
    db.commit()
    db.refresh(referral)
    return ReferralResponse.model_validate(referral)


@router.patch("/organization/referrals/{referral_id}/status", response_model=ReferralResponse)
@router.patch("/referrals/{referral_id}/status", response_model=ReferralResponse)
def update_referral_status(
    referral_id: str,
    payload: ReferralStatusUpdateRequest,
    current_user: User = Depends(
        require_roles(UserRole.SUPER_ADMIN, UserRole.ORGANIZATION_MANAGER)
    ),
    db: Session = Depends(get_db),
) -> ReferralResponse:
    referral = db.get(Referral, referral_id)
    if referral is None:
        raise AppError("Referral not found.", status_code=status.HTTP_404_NOT_FOUND, code="not_found")
    enforce_organization_access(current_user, referral.to_organization_id)
    referral.status = payload.status.value
    if payload.response_notes is not None:
        referral.response_notes = payload.response_notes
    referral.updated_by_user_id = current_user.id
    referral.updated_at = utc_now()

    write_audit_log(
        db,
        action="referral_status_updated",
        entity_type="referral",
        entity_id=referral.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=referral.to_organization_id,
        metadata={"status": referral.status},
    )
    db.commit()
    db.refresh(referral)
    return ReferralResponse.model_validate(referral)
