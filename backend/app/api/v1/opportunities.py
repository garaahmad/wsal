"""Opportunities browsing, publishing, and open-intent tracking endpoints."""

from __future__ import annotations

import uuid

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ...core.audit import write_audit_log
from ...core.dependencies import get_current_user, get_db, require_roles
from ...core.exceptions import AppError
from ...core.security import utc_now
from ...models.enums import OpportunityCategory, UserRole
from ...models.support import Opportunity
from ...models.user import User
from ...schemas.common import PaginatedResponse
from ...schemas.support import OpportunityCreateRequest, OpportunityResponse

router = APIRouter(tags=["Opportunities"])


@router.get("/opportunities", response_model=PaginatedResponse[OpportunityResponse])
def list_opportunities(
    category: OpportunityCategory | None = None,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    _current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> PaginatedResponse[OpportunityResponse]:
    stmt = select(Opportunity).where(Opportunity.is_active.is_(True))
    if category is not None:
        stmt = stmt.where(Opportunity.category == category.value)
    total = db.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    rows = db.scalars(
        stmt.order_by(Opportunity.created_at.desc()).offset(offset).limit(limit)
    ).all()
    return PaginatedResponse(
        items=[OpportunityResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.post(
    "/opportunities",
    response_model=OpportunityResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_opportunity(
    payload: OpportunityCreateRequest,
    current_user: User = Depends(
        require_roles(UserRole.SUPER_ADMIN, UserRole.ORGANIZATION_MANAGER)
    ),
    db: Session = Depends(get_db),
) -> OpportunityResponse:
    if not current_user.organization_id:
        raise AppError(
            "Organization assignment is required to publish an opportunity.",
            status_code=status.HTTP_400_BAD_REQUEST,
            code="organization_required",
        )
    opp = Opportunity(
        id=f"opp-{uuid.uuid4().hex[:14]}",
        organization_id=current_user.organization_id,
        title=payload.title.strip(),
        category=payload.category.value,
        description=payload.description.strip(),
        location=payload.location,
        application_url=payload.application_url,
        deadline=payload.deadline,
    )
    db.add(opp)
    write_audit_log(
        db,
        action="opportunity_created",
        entity_type="opportunity",
        entity_id=opp.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=opp.organization_id,
    )
    db.commit()
    db.refresh(opp)
    return OpportunityResponse.model_validate(opp)


@router.post("/opportunities/{opportunity_id}/open-intent", response_model=OpportunityResponse)
def record_opportunity_open_intent(
    opportunity_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> OpportunityResponse:
    opp = db.get(Opportunity, opportunity_id)
    if opp is None or not opp.is_active:
        raise AppError("Opportunity not found.", status_code=status.HTTP_404_NOT_FOUND, code="not_found")
    opp.open_intent_count += 1
    opp.updated_at = utc_now()
    write_audit_log(
        db,
        action="opportunity_open_intent",
        entity_type="opportunity",
        entity_id=opp.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=opp.organization_id,
    )
    db.commit()
    db.refresh(opp)
    return OpportunityResponse.model_validate(opp)
