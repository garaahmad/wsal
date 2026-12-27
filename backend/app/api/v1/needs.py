"""Needs management endpoints (list, detail, create, update, claim)."""

from __future__ import annotations

import uuid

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
from ...models.enums import NeedCategory, NeedStatus, UserRole
from ...models.operations import Need
from ...models.user import User
from ...schemas.common import PaginatedResponse
from ...schemas.operations import NeedCreateRequest, NeedResponse, NeedStatusUpdateRequest

router = APIRouter(tags=["Needs"])


@router.get("/needs", response_model=PaginatedResponse[NeedResponse])
def list_needs(
    category: NeedCategory | None = None,
    status_filter: NeedStatus | None = Query(default=None, alias="status"),
    shelter_id: str | None = None,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> PaginatedResponse[NeedResponse]:
    stmt = select(Need)
    if current_user.role == UserRole.BENEFICIARY.value:
        ben_ids = list(
            db.scalars(select(Beneficiary.id).where(Beneficiary.user_id == current_user.id)).all()
        )
        if not ben_ids:
            return PaginatedResponse(items=[], total=0, limit=limit, offset=offset)
        stmt = stmt.where(Need.beneficiary_id.in_(ben_ids))
    elif current_user.role != UserRole.SUPER_ADMIN.value:
        if current_user.organization_id:
            stmt = stmt.where(
                (Need.organization_id == current_user.organization_id)
                | (Need.claimed_by_organization_id == current_user.organization_id)
            )
        elif current_user.shelter_id:
            stmt = stmt.where(Need.shelter_id == current_user.shelter_id)
        else:
            return PaginatedResponse(items=[], total=0, limit=limit, offset=offset)

    if category is not None:
        stmt = stmt.where(Need.category == category.value)
    if status_filter is not None:
        stmt = stmt.where(Need.status == status_filter.value)
    if shelter_id:
        stmt = stmt.where(Need.shelter_id == shelter_id)

    total = db.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    rows = db.scalars(stmt.order_by(Need.created_at.desc()).offset(offset).limit(limit)).all()
    return PaginatedResponse(
        items=[NeedResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.post("/needs", response_model=NeedResponse, status_code=status.HTTP_201_CREATED)
def create_need(
    payload: NeedCreateRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> NeedResponse:
    beneficiary: Beneficiary | None = None
    if payload.beneficiary_id:
        beneficiary = db.get(Beneficiary, payload.beneficiary_id)
        if beneficiary is None:
            raise AppError(
                "Beneficiary not found.",
                status_code=status.HTTP_404_NOT_FOUND,
                code="beneficiary_not_found",
            )
        if current_user.role == UserRole.BENEFICIARY.value:
            if beneficiary.user_id != current_user.id:
                raise AppError("Forbidden.", status_code=status.HTTP_403_FORBIDDEN, code="forbidden")
        else:
            enforce_organization_access(current_user, beneficiary.organization_id)
    elif current_user.role == UserRole.BENEFICIARY.value:
        beneficiary = db.scalar(select(Beneficiary).where(Beneficiary.user_id == current_user.id))
        if beneficiary is None:
            raise AppError(
                "Complete beneficiary registration before submitting a need.",
                status_code=status.HTTP_400_BAD_REQUEST,
                code="beneficiary_profile_required",
            )
    else:
        raise AppError(
            "beneficiary_id is required when staff register a need.",
            status_code=status.HTTP_400_BAD_REQUEST,
            code="beneficiary_id_required",
        )

    need = Need(
        id=f"nd-{uuid.uuid4().hex[:14]}",
        reference_code=generate_reference_code("ND"),
        beneficiary_id=beneficiary.id,
        organization_id=beneficiary.organization_id or current_user.organization_id,
        shelter_id=payload.shelter_id or beneficiary.shelter_id,
        category=payload.category.value,
        urgency=payload.urgency.value,
        description=payload.description.strip(),
        attachments=payload.attachments,
        status=NeedStatus.SUBMITTED.value,
        created_by_user_id=current_user.id,
    )
    db.add(need)
    write_audit_log(
        db,
        action="need_created",
        entity_type="need",
        entity_id=need.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=need.organization_id,
        metadata={"category": need.category, "urgency": need.urgency},
    )
    db.commit()
    db.refresh(need)
    return NeedResponse.model_validate(need)


@router.get("/needs/{need_id}", response_model=NeedResponse)
def get_need(
    need_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> NeedResponse:
    need = db.get(Need, need_id)
    if need is None:
        raise AppError("Need not found.", status_code=status.HTTP_404_NOT_FOUND, code="not_found")
    if current_user.role == UserRole.BENEFICIARY.value:
        ben = db.get(Beneficiary, need.beneficiary_id)
        if ben is None or ben.user_id != current_user.id:
            raise AppError("Forbidden.", status_code=status.HTTP_403_FORBIDDEN, code="forbidden")
    else:
        enforce_organization_access(current_user, need.organization_id)
    return NeedResponse.model_validate(need)


@router.patch("/needs/{need_id}", response_model=NeedResponse)
def update_need_status(
    need_id: str,
    payload: NeedStatusUpdateRequest,
    current_user: User = Depends(
        require_roles(
            UserRole.SUPER_ADMIN,
            UserRole.ORGANIZATION_MANAGER,
            UserRole.SHELTER_MANAGER,
            UserRole.FIELD_WORKER,
        )
    ),
    db: Session = Depends(get_db),
) -> NeedResponse:
    need = db.get(Need, need_id)
    if need is None:
        raise AppError("Need not found.", status_code=status.HTTP_404_NOT_FOUND, code="not_found")
    enforce_organization_access(current_user, need.organization_id)
    need.status = payload.status.value
    need.updated_at = utc_now()
    write_audit_log(
        db,
        action="need_status_updated",
        entity_type="need",
        entity_id=need.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=need.organization_id,
        metadata={"status": need.status},
    )
    db.commit()
    db.refresh(need)
    return NeedResponse.model_validate(need)


@router.post("/needs/{need_id}/claim", response_model=NeedResponse)
def claim_need(
    need_id: str,
    current_user: User = Depends(
        require_roles(UserRole.SUPER_ADMIN, UserRole.ORGANIZATION_MANAGER, UserRole.FIELD_WORKER)
    ),
    db: Session = Depends(get_db),
) -> NeedResponse:
    need = db.get(Need, need_id)
    if need is None:
        raise AppError("Need not found.", status_code=status.HTTP_404_NOT_FOUND, code="not_found")
    if need.claimed_by_organization_id and need.claimed_by_organization_id != current_user.organization_id:
        raise AppError(
            "Need has already been claimed by another organization.",
            status_code=status.HTTP_409_CONFLICT,
            code="need_already_claimed",
        )
    if not current_user.organization_id and current_user.role != UserRole.SUPER_ADMIN.value:
        raise AppError(
            "An organization assignment is required to claim a need.",
            status_code=status.HTTP_400_BAD_REQUEST,
            code="organization_required",
        )
    enforce_organization_access(current_user, need.organization_id)
    need.claimed_by_organization_id = current_user.organization_id or need.organization_id
    need.status = NeedStatus.CLAIMED.value
    need.updated_at = utc_now()
    write_audit_log(
        db,
        action="need_claimed",
        entity_type="need",
        entity_id=need.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=need.claimed_by_organization_id,
    )
    db.commit()
    db.refresh(need)
    return NeedResponse.model_validate(need)
