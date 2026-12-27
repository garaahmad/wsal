"""Statistics, coverage analytics, and role-aware dashboard summary endpoints."""

from __future__ import annotations

from fastapi import APIRouter, Depends
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ...core.dependencies import enforce_organization_access, get_db, require_roles
from ...models.beneficiary import Beneficiary, Family
from ...models.enums import DuplicateWarningStatus, NeedStatus, UserRole
from ...models.operations import AidRecord, DuplicateWarningRecord, Need, ServiceRequest
from ...models.organization import Organization, Shelter
from ...models.support import Opportunity
from ...models.user import User
from ...schemas.system import StatisticsResponse

router = APIRouter(tags=["Statistics & Analytics"])


def _compute_statistics(db: Session, *, current_user: User) -> StatisticsResponse:
    enforce_organization_access(current_user, current_user.organization_id)
    is_global = current_user.role == UserRole.SUPER_ADMIN.value
    org_id = None if is_global else current_user.organization_id

    org_count = db.scalar(select(func.count(Organization.id))) or 0
    shelter_count = db.scalar(select(func.count(Shelter.id)).where(Shelter.is_active.is_(True))) or 0

    ben_stmt = select(func.count(Beneficiary.id))
    fam_stmt = select(func.count(Family.id))
    open_needs_stmt = select(func.count(Need.id)).where(Need.status != NeedStatus.FULFILLED.value)
    fulfilled_needs_stmt = select(func.count(Need.id)).where(Need.status == NeedStatus.FULFILLED.value)
    sr_stmt = select(func.count(ServiceRequest.id))
    aid_stmt = select(func.count(AidRecord.id))
    dup_stmt = select(func.count(DuplicateWarningRecord.id)).where(
        DuplicateWarningRecord.status == DuplicateWarningStatus.OPEN.value
    )
    need_cat_stmt = select(Need.category, func.count(Need.id)).group_by(Need.category)
    aid_cat_stmt = select(AidRecord.aid_category, func.count(AidRecord.id)).group_by(
        AidRecord.aid_category
    )

    if not is_global:
        ben_stmt = ben_stmt.where(Beneficiary.organization_id == org_id)
        fam_stmt = fam_stmt.where(Family.organization_id == org_id)
        open_needs_stmt = open_needs_stmt.where(Need.organization_id == org_id)
        fulfilled_needs_stmt = fulfilled_needs_stmt.where(Need.organization_id == org_id)
        sr_stmt = sr_stmt.where(ServiceRequest.organization_id == org_id)
        aid_stmt = aid_stmt.where(AidRecord.organization_id == org_id)
        dup_stmt = dup_stmt.where(DuplicateWarningRecord.organization_id == org_id)
        need_cat_stmt = need_cat_stmt.where(Need.organization_id == org_id)
        aid_cat_stmt = aid_cat_stmt.where(AidRecord.organization_id == org_id)

    opp_count = (
        db.scalar(select(func.count(Opportunity.id)).where(Opportunity.is_active.is_(True))) or 0
    )

    return StatisticsResponse(
        scope="global" if is_global else f"organization:{org_id or 'unassigned'}",
        organizations_count=org_count,
        shelters_count=shelter_count,
        beneficiaries_count=db.scalar(ben_stmt) or 0,
        families_count=db.scalar(fam_stmt) or 0,
        open_needs_count=db.scalar(open_needs_stmt) or 0,
        fulfilled_needs_count=db.scalar(fulfilled_needs_stmt) or 0,
        service_requests_count=db.scalar(sr_stmt) or 0,
        aid_records_count=db.scalar(aid_stmt) or 0,
        open_duplicate_warnings_count=db.scalar(dup_stmt) or 0,
        active_opportunities_count=opp_count,
        needs_by_category={str(k): int(v) for k, v in db.execute(need_cat_stmt).all()},
        aid_by_category={str(k): int(v) for k, v in db.execute(aid_cat_stmt).all()},
    )


@router.get("/dashboard/summary", response_model=StatisticsResponse)
def dashboard_summary(
    current_user: User = Depends(require_roles(*UserRole.staff_roles())),
    db: Session = Depends(get_db),
) -> StatisticsResponse:
    return _compute_statistics(db, current_user=current_user)


@router.get("/statistics", response_model=StatisticsResponse)
@router.get("/analytics/coverage", response_model=StatisticsResponse)
def coverage_analytics(
    current_user: User = Depends(
        require_roles(
            UserRole.SUPER_ADMIN,
            UserRole.ORGANIZATION_MANAGER,
            UserRole.SHELTER_MANAGER,
            UserRole.FIELD_WORKER,
        )
    ),
    db: Session = Depends(get_db),
) -> StatisticsResponse:
    return _compute_statistics(db, current_user=current_user)
