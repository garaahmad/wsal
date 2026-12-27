"""Beneficiary registration, family management, and beneficiary dashboard endpoints."""

from __future__ import annotations

import uuid
from typing import Any

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session, joinedload

from ...core.audit import write_audit_log
from ...core.config import Settings
from ...core.dependencies import (
    enforce_organization_access,
    get_current_user,
    get_db,
    get_settings,
    require_roles,
)
from ...core.exceptions import AppError
from ...core.security import generate_reference_code, hash_identifier
from ...models.beneficiary import Beneficiary, ConsentRecord, Family, FamilyMember
from ...models.enums import ConsentPurpose, NeedStatus, UrgencyLevel, UserRole
from ...models.operations import AidRecord, Need, ServiceRequest
from ...models.organization import Shelter
from ...models.system import Notification
from ...models.user import User
from ...schemas.beneficiary import (
    BeneficiaryRegisterRequest,
    BeneficiaryResponse,
    FamilyCreateRequest,
    FamilyResponse,
)
from ...schemas.common import PaginatedResponse
from ...schemas.ocr import ExtractedRecordFields
from ...schemas.operations import AidRecordResponse, NeedResponse, ServiceRequestResponse
from ...services.duplicate_service import (
    detect_duplicates_for_record,
    load_org_comparison_records,
    normalize_name_for_matching,
    persist_duplicate_warnings,
)

router = APIRouter(tags=["Beneficiaries & Families"])


def _load_beneficiary_response(db: Session, beneficiary_id: str, dup_count: int = 0) -> BeneficiaryResponse:
    ben = db.scalar(
        select(Beneficiary)
        .options(joinedload(Beneficiary.families).joinedload(Family.members))
        .where(Beneficiary.id == beneficiary_id)
    )
    assert ben is not None
    resp = BeneficiaryResponse.model_validate(ben)
    resp.duplicate_warnings_count = dup_count
    return resp


@router.post(
    "/beneficiaries/register",
    response_model=BeneficiaryResponse,
    status_code=status.HTTP_201_CREATED,
)
@router.post(
    "/beneficiaries",
    response_model=BeneficiaryResponse,
    status_code=status.HTTP_201_CREATED,
)
def register_beneficiary(
    payload: BeneficiaryRegisterRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> BeneficiaryResponse:
    if not payload.consent.data_processing_consented:
        raise AppError(
            "Explicit beneficiary consent is required before registration.",
            status_code=status.HTTP_400_BAD_REQUEST,
            code="consent_required",
        )

    org_id = payload.organization_id or current_user.organization_id
    if current_user.role != UserRole.SUPER_ADMIN.value and payload.organization_id:
        if current_user.organization_id and payload.organization_id != current_user.organization_id:
            raise AppError(
                "Cannot register beneficiaries under another organization.",
                status_code=status.HTTP_403_FORBIDDEN,
                code="organization_access_denied",
            )

    shelter_id = payload.shelter_id or current_user.shelter_id
    shelter_name: str | None = None
    if shelter_id:
        shelter = db.get(Shelter, shelter_id)
        if shelter is None:
            raise AppError("Shelter not found.", status_code=status.HTTP_404_NOT_FOUND, code="shelter_not_found")
        if org_id is not None and shelter.organization_id != org_id:
            raise AppError("Shelter belongs to another organization.", status_code=403)
        shelter_name = shelter.name
        if org_id is None:
            org_id = shelter.organization_id

    ben_id = f"ben-{uuid.uuid4().hex[:14]}"
    ref_code = generate_reference_code("AB")
    household_size = payload.household_size or (len(payload.household_members) + 1)

    # Run non-destructive duplicate check within the owning organization
    existing = load_org_comparison_records(db, organization_id=org_id) if org_id else []
    candidate_fields = ExtractedRecordFields(
        full_name=payload.full_name,
        beneficiary_reference=ref_code,
        family_size=household_size,
        shelter=shelter_name,
        phone_number=payload.phone_number,
    )
    warnings = detect_duplicates_for_record(candidate_fields, existing)

    beneficiary = Beneficiary(
        id=ben_id,
        reference_code=ref_code,
        user_id=current_user.id if current_user.role == UserRole.BENEFICIARY.value else None,
        organization_id=org_id,
        shelter_id=shelter_id,
        full_name=payload.full_name.strip(),
        normalized_name=normalize_name_for_matching(payload.full_name),
        phone_number=payload.phone_number.strip() if payload.phone_number else None,
        alternative_contact=payload.alternative_contact,
        national_id_hash=(
            hash_identifier(payload.national_id, secret=settings.jwt_secret_key)
            if payload.national_id
            else None
        ),
        is_verified=current_user.role in {r.value for r in UserRole.staff_roles()},
        created_by_user_id=current_user.id,
    )
    db.add(beneficiary)
    db.flush()

    family = Family(
        id=f"fam-{uuid.uuid4().hex[:14]}",
        reference_code=generate_reference_code("FAM"),
        beneficiary_id=ben_id,
        organization_id=org_id,
        shelter_id=shelter_id,
        family_name=(payload.family_name or payload.full_name).strip(),
        head_of_household_name=payload.full_name.strip(),
        household_size=household_size,
        special_notes=payload.special_notes,
    )
    db.add(family)
    db.flush()

    for member in payload.household_members:
        db.add(
            FamilyMember(
                id=f"mem-{uuid.uuid4().hex[:14]}",
                family_id=family.id,
                full_name=member.full_name.strip(),
                relationship_to_head=member.relationship_to_head,
                age=member.age,
                gender=member.gender,
                has_disability=member.has_disability,
                medical_notes=member.medical_notes,
            )
        )

    db.add(
        ConsentRecord(
            id=f"cns-{uuid.uuid4().hex[:14]}",
            beneficiary_id=ben_id,
            user_id=current_user.id,
            organization_id=org_id,
            purpose=ConsentPurpose.BENEFICIARY_REGISTRATION.value,
            granted=True,
            consent_version=payload.consent.consent_version,
            captured_by_user_id=current_user.id,
            metadata_json={
                "aid_coordination_consented": payload.consent.aid_coordination_consented,
            },
        )
    )

    for category in payload.selected_needs:
        db.add(
            Need(
                id=f"nd-{uuid.uuid4().hex[:14]}",
                reference_code=generate_reference_code("ND"),
                beneficiary_id=ben_id,
                organization_id=org_id,
                shelter_id=shelter_id,
                category=category.value,
                urgency=UrgencyLevel.MEDIUM.value,
                description=(
                    payload.special_notes
                    if payload.special_notes
                    else f"Registered during beneficiary intake ({category.value})."
                ),
                status=NeedStatus.SUBMITTED.value,
                created_by_user_id=current_user.id,
            )
        )

    if warnings:
        persist_duplicate_warnings(
            db,
            organization_id=org_id,
            entity_type="beneficiary",
            source_entity_id=ben_id,
            warnings=warnings,
        )

    write_audit_log(
        db,
        action="beneficiary_registered",
        entity_type="beneficiary",
        entity_id=ben_id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=org_id,
        metadata={
            "household_size": household_size,
            "duplicate_warnings": len(warnings),
            "needs_count": len(payload.selected_needs),
        },
    )
    db.commit()
    return _load_beneficiary_response(db, ben_id, dup_count=len(warnings))


@router.get("/beneficiaries", response_model=PaginatedResponse[BeneficiaryResponse])
def list_beneficiaries(
    search: str | None = None,
    shelter_id: str | None = None,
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
) -> PaginatedResponse[BeneficiaryResponse]:
    stmt = select(Beneficiary)
    if current_user.role != UserRole.SUPER_ADMIN.value:
        if current_user.organization_id:
            stmt = stmt.where(Beneficiary.organization_id == current_user.organization_id)
        elif current_user.shelter_id:
            stmt = stmt.where(Beneficiary.shelter_id == current_user.shelter_id)
        else:
            return PaginatedResponse(items=[], total=0, limit=limit, offset=offset)
    if shelter_id:
        stmt = stmt.where(Beneficiary.shelter_id == shelter_id)
    if search:
        norm = normalize_name_for_matching(search)
        stmt = stmt.where(
            Beneficiary.normalized_name.contains(norm)
            | Beneficiary.reference_code.ilike(f"%{search.strip()}%")
        )

    total = db.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    rows = (
        db.scalars(
            stmt.options(joinedload(Beneficiary.families).joinedload(Family.members))
            .order_by(Beneficiary.created_at.desc())
            .offset(offset)
            .limit(limit)
        )
        .unique()
        .all()
    )
    return PaginatedResponse(
        items=[BeneficiaryResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.get("/beneficiaries/me/dashboard")
def beneficiary_me_dashboard(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    ben = db.scalar(
        select(Beneficiary)
        .options(joinedload(Beneficiary.families).joinedload(Family.members))
        .where(Beneficiary.user_id == current_user.id)
    )
    unread = (
        db.scalar(
            select(func.count(Notification.id)).where(
                Notification.user_id == current_user.id,
                Notification.is_read.is_(False),
            )
        )
        or 0
    )
    if ben is None:
        return {
            "profile": None,
            "needs": [],
            "service_requests": [],
            "aid_history": [],
            "unread_notifications": unread,
        }

    needs = db.scalars(
        select(Need).where(Need.beneficiary_id == ben.id).order_by(Need.created_at.desc())
    ).all()
    requests = db.scalars(
        select(ServiceRequest)
        .where(ServiceRequest.beneficiary_id == ben.id)
        .order_by(ServiceRequest.created_at.desc())
    ).all()
    aid = db.scalars(
        select(AidRecord)
        .where(AidRecord.beneficiary_id == ben.id)
        .order_by(AidRecord.delivery_date.desc())
    ).all()

    return {
        "profile": BeneficiaryResponse.model_validate(ben).model_dump(mode="json"),
        "needs": [NeedResponse.model_validate(n).model_dump(mode="json") for n in needs],
        "service_requests": [
            ServiceRequestResponse.model_validate(r).model_dump(mode="json") for r in requests
        ],
        "aid_history": [AidRecordResponse.model_validate(a).model_dump(mode="json") for a in aid],
        "unread_notifications": unread,
    }


@router.get("/beneficiaries/me/aid-history", response_model=list[AidRecordResponse])
def beneficiary_me_aid_history(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> list[AidRecordResponse]:
    ben = db.scalar(select(Beneficiary).where(Beneficiary.user_id == current_user.id))
    if ben is None:
        return []
    rows = db.scalars(
        select(AidRecord)
        .where(AidRecord.beneficiary_id == ben.id)
        .order_by(AidRecord.delivery_date.desc())
    ).all()
    return [AidRecordResponse.model_validate(r) for r in rows]


@router.get("/beneficiaries/{beneficiary_id}", response_model=BeneficiaryResponse)
def get_beneficiary(
    beneficiary_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> BeneficiaryResponse:
    ben = db.scalar(
        select(Beneficiary)
        .options(joinedload(Beneficiary.families).joinedload(Family.members))
        .where(Beneficiary.id == beneficiary_id)
    )
    if ben is None:
        raise AppError("Beneficiary not found.", status_code=status.HTTP_404_NOT_FOUND, code="not_found")
    if current_user.role == UserRole.BENEFICIARY.value:
        if ben.user_id != current_user.id:
            raise AppError(
                "You may only view your own beneficiary profile.",
                status_code=status.HTTP_403_FORBIDDEN,
                code="forbidden",
            )
    else:
        enforce_organization_access(current_user, ben.organization_id)
    return BeneficiaryResponse.model_validate(ben)


@router.get("/families", response_model=PaginatedResponse[FamilyResponse])
def list_families(
    shelter_id: str | None = None,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> PaginatedResponse[FamilyResponse]:
    stmt = select(Family)
    if current_user.role == UserRole.BENEFICIARY.value:
        ben_ids = list(
            db.scalars(select(Beneficiary.id).where(Beneficiary.user_id == current_user.id)).all()
        )
        if not ben_ids:
            return PaginatedResponse(items=[], total=0, limit=limit, offset=offset)
        stmt = stmt.where(Family.beneficiary_id.in_(ben_ids))
    elif current_user.role != UserRole.SUPER_ADMIN.value:
        if current_user.organization_id:
            stmt = stmt.where(Family.organization_id == current_user.organization_id)
        elif current_user.shelter_id:
            stmt = stmt.where(Family.shelter_id == current_user.shelter_id)
        else:
            return PaginatedResponse(items=[], total=0, limit=limit, offset=offset)
    if shelter_id:
        stmt = stmt.where(Family.shelter_id == shelter_id)

    total = db.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    rows = (
        db.scalars(
            stmt.options(joinedload(Family.members))
            .order_by(Family.created_at.desc())
            .offset(offset)
            .limit(limit)
        )
        .unique()
        .all()
    )
    return PaginatedResponse(
        items=[FamilyResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.post(
    "/families",
    response_model=FamilyResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_family(
    payload: FamilyCreateRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> FamilyResponse:
    ben = db.get(Beneficiary, payload.beneficiary_id)
    if ben is None:
        raise AppError("Beneficiary not found.", status_code=status.HTTP_404_NOT_FOUND, code="not_found")
    if current_user.role == UserRole.BENEFICIARY.value:
        if ben.user_id != current_user.id:
            raise AppError("Forbidden.", status_code=status.HTTP_403_FORBIDDEN, code="forbidden")
    else:
        enforce_organization_access(current_user, ben.organization_id)

    if payload.shelter_id:
        shelter = db.get(Shelter, payload.shelter_id)
        if shelter is None or shelter.organization_id != ben.organization_id:
            raise AppError("Shelter must belong to the beneficiary organization.", status_code=422)

    fam = Family(
        id=f"fam-{uuid.uuid4().hex[:14]}",
        reference_code=generate_reference_code("FAM"),
        beneficiary_id=ben.id,
        organization_id=ben.organization_id,
        shelter_id=payload.shelter_id or ben.shelter_id,
        family_name=payload.family_name.strip(),
        head_of_household_name=payload.head_of_household_name.strip(),
        household_size=payload.household_size or (len(payload.members) + 1),
        special_notes=payload.special_notes,
    )
    db.add(fam)
    db.flush()

    for member in payload.members:
        db.add(
            FamilyMember(
                id=f"mem-{uuid.uuid4().hex[:14]}",
                family_id=fam.id,
                full_name=member.full_name.strip(),
                relationship_to_head=member.relationship_to_head,
                age=member.age,
                gender=member.gender,
                has_disability=member.has_disability,
                medical_notes=member.medical_notes,
            )
        )

    write_audit_log(
        db,
        action="family_created",
        entity_type="family",
        entity_id=fam.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=fam.organization_id,
    )
    db.commit()
    loaded = db.scalar(
        select(Family).options(joinedload(Family.members)).where(Family.id == fam.id)
    )
    assert loaded is not None
    return FamilyResponse.model_validate(loaded)
