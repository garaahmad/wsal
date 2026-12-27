"""Organization, Shelter, Service Catalog, Role Dashboards, and privacy-safe Map endpoints."""

from __future__ import annotations

import uuid
from typing import Any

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
from ...core.security import utc_now
from ...models.beneficiary import Family
from ...models.enums import DuplicateWarningStatus, NeedStatus, ReferralStatus, UserRole
from ...models.operations import AidRecord, DuplicateWarningRecord, Need, Service
from ...models.organization import Organization, Shelter
from ...models.support import FieldVisit, Referral
from ...models.user import User
from ...schemas.common import PaginatedResponse
from ...schemas.operations import (
    ServiceCatalogCreateRequest,
    ServiceCatalogResponse,
    ServiceCatalogToggleRequest,
)
from ...schemas.organization import (
    OperationalLocationResponse,
    OrganizationCreate,
    OrganizationResponse,
    ShelterCreate,
    ShelterResponse,
)

router = APIRouter(tags=["Organizations & Shelters"])


@router.get("/organizations", response_model=PaginatedResponse[OrganizationResponse])
def list_organizations(
    region: str | None = None,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    _current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> PaginatedResponse[OrganizationResponse]:
    stmt = select(Organization)
    if region:
        stmt = stmt.where(Organization.region == region)
    total = db.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    rows = db.scalars(stmt.order_by(Organization.name.asc()).offset(offset).limit(limit)).all()
    return PaginatedResponse(
        items=[OrganizationResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.post(
    "/organizations",
    response_model=OrganizationResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_organization(
    payload: OrganizationCreate,
    current_user: User = Depends(require_roles(UserRole.SUPER_ADMIN)),
    db: Session = Depends(get_db),
) -> OrganizationResponse:
    if db.scalar(select(Organization).where(Organization.code == payload.code.strip())) is not None:
        raise AppError(
            "Organization code already exists.",
            status_code=status.HTTP_409_CONFLICT,
            code="organization_code_exists",
        )
    org = Organization(
        id=f"org-{uuid.uuid4().hex[:12]}",
        code=payload.code.strip(),
        name=payload.name.strip(),
        description=payload.description,
        contact_email=payload.contact_email,
        contact_phone=payload.contact_phone,
        region=payload.region,
    )
    db.add(org)
    write_audit_log(
        db,
        action="organization_created",
        entity_type="organization",
        entity_id=org.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=org.id,
    )
    db.commit()
    db.refresh(org)
    return OrganizationResponse.model_validate(org)


@router.get("/shelters", response_model=list[ShelterResponse])
def list_shelters(
    region: str | None = None,
    _current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[ShelterResponse]:
    stmt = select(Shelter).where(Shelter.is_active.is_(True))
    if region:
        stmt = stmt.where(Shelter.region == region)
    shelters = db.scalars(stmt.order_by(Shelter.name.asc())).all()

    counts = dict(
        db.execute(
            select(Family.shelter_id, func.count(Family.id))
            .where(Family.shelter_id.is_not(None))
            .group_by(Family.shelter_id)
        ).all()
    )
    results: list[ShelterResponse] = []
    for sh in shelters:
        item = ShelterResponse.model_validate(sh)
        item.registered_families_count = int(counts.get(sh.id, 0))
        results.append(item)
    return results


@router.post(
    "/shelters",
    response_model=ShelterResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_shelter(
    payload: ShelterCreate,
    current_user: User = Depends(require_roles(UserRole.SUPER_ADMIN, UserRole.SHELTER_MANAGER)),
    db: Session = Depends(get_db),
) -> ShelterResponse:
    if db.scalar(select(Shelter).where(Shelter.code == payload.code.strip())) is not None:
        raise AppError(
            "Shelter code already exists.",
            status_code=status.HTTP_409_CONFLICT,
            code="shelter_code_exists",
        )
    enforce_organization_access(current_user, payload.organization_id or current_user.organization_id)
    sh = Shelter(
        id=f"sh-{uuid.uuid4().hex[:12]}",
        code=payload.code.strip(),
        name=payload.name.strip(),
        region=payload.region.strip(),
        address=payload.address,
        latitude=payload.latitude,
        longitude=payload.longitude,
        capacity_families=payload.capacity_families,
        organization_id=payload.organization_id or current_user.organization_id,
        manager_user_id=current_user.id if current_user.role == UserRole.SHELTER_MANAGER.value else None,
        contact_phone=payload.contact_phone,
        utilities=payload.utilities,
    )
    db.add(sh)
    write_audit_log(
        db,
        action="shelter_created",
        entity_type="shelter",
        entity_id=sh.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=sh.organization_id,
    )
    db.commit()
    db.refresh(sh)
    return ShelterResponse.model_validate(sh)


@router.get("/organization/services", response_model=list[ServiceCatalogResponse])
def list_organization_services(
    organization_id: str | None = None,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[ServiceCatalogResponse]:
    stmt = select(Service)
    if organization_id:
        stmt = stmt.where(Service.organization_id == organization_id)
    elif current_user.role in {UserRole.ORGANIZATION_MANAGER.value, UserRole.FIELD_WORKER.value}:
        if current_user.organization_id:
            stmt = stmt.where(Service.organization_id == current_user.organization_id)
    rows = db.scalars(stmt.order_by(Service.created_at.desc())).all()
    return [ServiceCatalogResponse.model_validate(r) for r in rows]


@router.post(
    "/organization/services",
    response_model=ServiceCatalogResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_organization_service(
    payload: ServiceCatalogCreateRequest,
    current_user: User = Depends(
        require_roles(UserRole.SUPER_ADMIN, UserRole.ORGANIZATION_MANAGER)
    ),
    db: Session = Depends(get_db),
) -> ServiceCatalogResponse:
    if not current_user.organization_id:
        raise AppError(
            "Organization manager account must be linked to an organization.",
            status_code=status.HTTP_400_BAD_REQUEST,
            code="organization_required",
        )
    svc = Service(
        id=f"svc-{uuid.uuid4().hex[:12]}",
        organization_id=current_user.organization_id,
        shelter_id=payload.shelter_id,
        name=payload.name.strip(),
        category=payload.category.value,
        description=payload.description,
        eligibility_notes=payload.eligibility_notes,
        contact_phone=payload.contact_phone,
        is_active=payload.is_active,
    )
    db.add(svc)
    write_audit_log(
        db,
        action="service_created",
        entity_type="service",
        entity_id=svc.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=svc.organization_id,
    )
    db.commit()
    db.refresh(svc)
    return ServiceCatalogResponse.model_validate(svc)


@router.patch("/organization/services/{service_id}", response_model=ServiceCatalogResponse)
def toggle_organization_service(
    service_id: str,
    payload: ServiceCatalogToggleRequest,
    current_user: User = Depends(
        require_roles(UserRole.SUPER_ADMIN, UserRole.ORGANIZATION_MANAGER)
    ),
    db: Session = Depends(get_db),
) -> ServiceCatalogResponse:
    svc = db.get(Service, service_id)
    if svc is None:
        raise AppError("Service not found.", status_code=status.HTTP_404_NOT_FOUND, code="not_found")
    enforce_organization_access(current_user, svc.organization_id)
    svc.is_active = payload.is_active
    svc.updated_at = utc_now()
    db.commit()
    db.refresh(svc)
    return ServiceCatalogResponse.model_validate(svc)


@router.get("/organization/dashboard")
def organization_dashboard(
    current_user: User = Depends(
        require_roles(UserRole.SUPER_ADMIN, UserRole.ORGANIZATION_MANAGER, UserRole.FIELD_WORKER)
    ),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    org_id = current_user.organization_id
    needs_stmt = select(func.count(Need.id)).where(Need.status != NeedStatus.FULFILLED.value)
    aid_stmt = select(func.count(AidRecord.id))
    ref_stmt = select(func.count(Referral.id)).where(Referral.status == ReferralStatus.PENDING.value)
    svc_stmt = select(func.count(Service.id)).where(Service.is_active.is_(True))

    if org_id and current_user.role != UserRole.SUPER_ADMIN.value:
        needs_stmt = needs_stmt.where(
            (Need.organization_id == org_id) | (Need.claimed_by_organization_id == org_id)
        )
        aid_stmt = aid_stmt.where(AidRecord.organization_id == org_id)
        ref_stmt = ref_stmt.where(Referral.to_organization_id == org_id)
        svc_stmt = svc_stmt.where(Service.organization_id == org_id)

    return {
        "organization_id": org_id,
        "open_needs_count": db.scalar(needs_stmt) or 0,
        "aid_distributions_count": db.scalar(aid_stmt) or 0,
        "pending_referrals_count": db.scalar(ref_stmt) or 0,
        "active_services_count": db.scalar(svc_stmt) or 0,
    }


@router.get("/shelter-manager/dashboard")
def shelter_manager_dashboard(
    current_user: User = Depends(
        require_roles(UserRole.SUPER_ADMIN, UserRole.SHELTER_MANAGER)
    ),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    shelter_id = current_user.shelter_id
    shelter = db.get(Shelter, shelter_id) if shelter_id else None

    fam_stmt = select(func.count(Family.id))
    needs_stmt = select(func.count(Need.id)).where(Need.status != NeedStatus.FULFILLED.value)
    dup_stmt = select(func.count(DuplicateWarningRecord.id)).where(
        DuplicateWarningRecord.status == DuplicateWarningStatus.OPEN.value
    )
    visit_stmt = select(func.count(FieldVisit.id))

    if shelter_id and current_user.role != UserRole.SUPER_ADMIN.value:
        fam_stmt = fam_stmt.where(Family.shelter_id == shelter_id)
        needs_stmt = needs_stmt.where(Need.shelter_id == shelter_id)
        visit_stmt = visit_stmt.where(FieldVisit.shelter_id == shelter_id)
    if current_user.organization_id and current_user.role != UserRole.SUPER_ADMIN.value:
        dup_stmt = dup_stmt.where(
            DuplicateWarningRecord.organization_id == current_user.organization_id
        )

    registered_families = db.scalar(fam_stmt) or 0
    capacity = shelter.capacity_families if shelter else 0
    occupancy_rate = round((registered_families / capacity) * 100, 1) if capacity > 0 else 0.0

    return {
        "shelter_id": shelter_id,
        "shelter_name": shelter.name if shelter else None,
        "capacity_families": capacity,
        "registered_families_count": registered_families,
        "occupancy_rate_percent": occupancy_rate,
        "open_needs_count": db.scalar(needs_stmt) or 0,
        "open_duplicate_warnings_count": db.scalar(dup_stmt) or 0,
        "field_visits_count": db.scalar(visit_stmt) or 0,
    }


@router.get("/map/locations", response_model=list[OperationalLocationResponse])
@router.get("/locations/operational", response_model=list[OperationalLocationResponse])
def list_operational_locations(
    region: str | None = None,
    _current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[OperationalLocationResponse]:
    """Returns shelters & authorized facilities only — NEVER beneficiary coordinates."""
    stmt = select(Shelter).where(Shelter.is_active.is_(True))
    if region:
        stmt = stmt.where(Shelter.region == region)
    shelters = db.scalars(stmt.order_by(Shelter.name.asc())).all()
    counts = dict(
        db.execute(
            select(Family.shelter_id, func.count(Family.id))
            .where(Family.shelter_id.is_not(None))
            .group_by(Family.shelter_id)
        ).all()
    )
    return [
        OperationalLocationResponse(
            id=sh.id,
            name=sh.name,
            location_type="shelter",
            region=sh.region,
            latitude=sh.latitude,
            longitude=sh.longitude,
            capacity_families=sh.capacity_families,
            registered_families_count=int(counts.get(sh.id, 0)),
            contact_phone=sh.contact_phone,
            utilities=list(sh.utilities or []),
        )
        for sh in shelters
    ]
