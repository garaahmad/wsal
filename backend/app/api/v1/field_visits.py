"""Field visit request and approval workflow endpoints."""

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
from ...models.enums import FieldVisitStatus, UserRole
from ...models.organization import Shelter
from ...models.support import FieldVisit
from ...models.user import User
from ...schemas.common import PaginatedResponse
from ...schemas.support import (
    FieldVisitCreateRequest,
    FieldVisitDecisionRequest,
    FieldVisitResponse,
)

router = APIRouter(tags=["Field Visits"])


@router.get("/field-visits", response_model=PaginatedResponse[FieldVisitResponse])
def list_field_visits(
    status_filter: FieldVisitStatus | None = Query(default=None, alias="status"),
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
) -> PaginatedResponse[FieldVisitResponse]:
    stmt = select(FieldVisit)
    if current_user.role != UserRole.SUPER_ADMIN.value:
        if current_user.organization_id:
            stmt = stmt.where(FieldVisit.organization_id == current_user.organization_id)
        elif current_user.shelter_id:
            stmt = stmt.where(FieldVisit.shelter_id == current_user.shelter_id)
        else:
            stmt = stmt.where(FieldVisit.requested_by_user_id == current_user.id)
    if status_filter is not None:
        stmt = stmt.where(FieldVisit.status == status_filter.value)

    total = db.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    rows = db.scalars(
        stmt.order_by(FieldVisit.created_at.desc()).offset(offset).limit(limit)
    ).all()
    return PaginatedResponse(
        items=[FieldVisitResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.post(
    "/field-visits",
    response_model=FieldVisitResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_field_visit(
    payload: FieldVisitCreateRequest,
    current_user: User = Depends(
        require_roles(
            UserRole.SUPER_ADMIN,
            UserRole.SHELTER_MANAGER,
            UserRole.ORGANIZATION_MANAGER,
            UserRole.FIELD_WORKER,
        )
    ),
    db: Session = Depends(get_db),
) -> FieldVisitResponse:
    shelter = db.get(Shelter, payload.shelter_id)
    if shelter is None:
        raise AppError("Shelter not found.", status_code=status.HTTP_404_NOT_FOUND, code="shelter_not_found")

    org_id = payload.organization_id or current_user.organization_id or shelter.organization_id
    enforce_organization_access(current_user, org_id)
    enforce_organization_access(current_user, shelter.organization_id)
    visit = FieldVisit(
        id=f"fv-{uuid.uuid4().hex[:14]}",
        reference_code=generate_reference_code("FV"),
        shelter_id=shelter.id,
        organization_id=org_id,
        requested_by_user_id=current_user.id,
        purpose=payload.purpose.strip(),
        urgency=payload.urgency.value,
        preferred_date=payload.preferred_date,
        status=FieldVisitStatus.REQUESTED.value,
    )
    db.add(visit)
    write_audit_log(
        db,
        action="field_visit_requested",
        entity_type="field_visit",
        entity_id=visit.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=org_id,
    )
    db.commit()
    db.refresh(visit)
    return FieldVisitResponse.model_validate(visit)


@router.post("/admin/field-visits/{visit_id}/decision", response_model=FieldVisitResponse)
@router.patch("/field-visits/{visit_id}/decision", response_model=FieldVisitResponse)
def decide_field_visit(
    visit_id: str,
    payload: FieldVisitDecisionRequest,
    current_user: User = Depends(
        require_roles(UserRole.SUPER_ADMIN, UserRole.ORGANIZATION_MANAGER)
    ),
    db: Session = Depends(get_db),
) -> FieldVisitResponse:
    visit = db.get(FieldVisit, visit_id)
    if visit is None:
        raise AppError("Field visit not found.", status_code=status.HTTP_404_NOT_FOUND, code="not_found")
    enforce_organization_access(current_user, visit.organization_id)

    now = utc_now()
    visit.status = payload.status.value
    if payload.assigned_worker_id is not None:
        visit.assigned_worker_id = payload.assigned_worker_id
    if payload.decision_notes is not None:
        visit.decision_notes = payload.decision_notes
    visit.decided_by_user_id = current_user.id
    visit.decided_at = now
    visit.updated_at = now

    write_audit_log(
        db,
        action="field_visit_decided",
        entity_type="field_visit",
        entity_id=visit.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=visit.organization_id,
        metadata={"status": visit.status},
    )
    db.commit()
    db.refresh(visit)
    return FieldVisitResponse.model_validate(visit)
