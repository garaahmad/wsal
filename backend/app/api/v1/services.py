"""Service requests endpoints (including confidential legal & psychological support)."""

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
from ...models.enums import ServiceCategory, ServiceRequestStatus, UserRole
from ...models.operations import ServiceRequest
from ...models.user import User
from ...schemas.common import PaginatedResponse
from ...schemas.operations import (
    ServiceRequestCreateRequest,
    ServiceRequestResponse,
    ServiceRequestUpdateRequest,
)

router = APIRouter(tags=["Service Requests"])

_CONFIDENTIAL_BY_DEFAULT_CATEGORIES = {
    ServiceCategory.LEGAL,
    ServiceCategory.PSYCHOLOGICAL,
    ServiceCategory.PROTECTION,
}


@router.get("/service-requests", response_model=PaginatedResponse[ServiceRequestResponse])
def list_service_requests(
    category: ServiceCategory | None = None,
    status_filter: ServiceRequestStatus | None = Query(default=None, alias="status"),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> PaginatedResponse[ServiceRequestResponse]:
    stmt = select(ServiceRequest)
    if current_user.role == UserRole.BENEFICIARY.value:
        ben_ids = list(
            db.scalars(select(Beneficiary.id).where(Beneficiary.user_id == current_user.id)).all()
        )
        if not ben_ids:
            return PaginatedResponse(items=[], total=0, limit=limit, offset=offset)
        stmt = stmt.where(ServiceRequest.beneficiary_id.in_(ben_ids))
    elif current_user.role != UserRole.SUPER_ADMIN.value:
        if current_user.organization_id:
            stmt = stmt.where(ServiceRequest.organization_id == current_user.organization_id)
        else:
            return PaginatedResponse(items=[], total=0, limit=limit, offset=offset)

    if category is not None:
        stmt = stmt.where(ServiceRequest.category == category.value)
    if status_filter is not None:
        stmt = stmt.where(ServiceRequest.status == status_filter.value)

    total = db.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    rows = db.scalars(
        stmt.order_by(ServiceRequest.created_at.desc()).offset(offset).limit(limit)
    ).all()
    return PaginatedResponse(
        items=[ServiceRequestResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.post(
    "/service-requests",
    response_model=ServiceRequestResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_service_request(
    payload: ServiceRequestCreateRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ServiceRequestResponse:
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
                "Complete beneficiary registration before submitting a service request.",
                status_code=status.HTTP_400_BAD_REQUEST,
                code="beneficiary_profile_required",
            )
    else:
        raise AppError(
            "beneficiary_id is required when staff create a service request.",
            status_code=status.HTTP_400_BAD_REQUEST,
            code="beneficiary_id_required",
        )

    if payload.organization_id and payload.organization_id != beneficiary.organization_id:
        raise AppError("Service request organization must match the beneficiary.", status_code=403)

    is_confidential = (
        payload.is_confidential
        if payload.is_confidential is not None
        else payload.category in _CONFIDENTIAL_BY_DEFAULT_CATEGORIES
    )
    req = ServiceRequest(
        id=f"sr-{uuid.uuid4().hex[:14]}",
        reference_code=generate_reference_code("SR"),
        beneficiary_id=beneficiary.id,
        organization_id=payload.organization_id or beneficiary.organization_id or current_user.organization_id,
        shelter_id=payload.shelter_id or beneficiary.shelter_id,
        service_id=payload.service_id,
        category=payload.category.value,
        urgency=payload.urgency.value,
        title=payload.title.strip(),
        description=payload.description.strip(),
        is_confidential=is_confidential,
        status=ServiceRequestStatus.SUBMITTED.value,
        created_by_user_id=current_user.id,
    )
    db.add(req)
    write_audit_log(
        db,
        action="service_request_created",
        entity_type="service_request",
        entity_id=req.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=req.organization_id,
        metadata={"category": req.category, "is_confidential": req.is_confidential},
    )
    db.commit()
    db.refresh(req)
    return ServiceRequestResponse.model_validate(req)


@router.get("/service-requests/{request_id}", response_model=ServiceRequestResponse)
def get_service_request(
    request_id: str,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> ServiceRequestResponse:
    req = db.get(ServiceRequest, request_id)
    if req is None:
        raise AppError(
            "Service request not found.",
            status_code=status.HTTP_404_NOT_FOUND,
            code="not_found",
        )
    if current_user.role == UserRole.BENEFICIARY.value:
        ben = db.get(Beneficiary, req.beneficiary_id)
        if ben is None or ben.user_id != current_user.id:
            raise AppError("Forbidden.", status_code=status.HTTP_403_FORBIDDEN, code="forbidden")
    else:
        enforce_organization_access(current_user, req.organization_id)
    return ServiceRequestResponse.model_validate(req)


@router.patch("/service-requests/{request_id}", response_model=ServiceRequestResponse)
def update_service_request(
    request_id: str,
    payload: ServiceRequestUpdateRequest,
    current_user: User = Depends(
        require_roles(
            UserRole.SUPER_ADMIN,
            UserRole.ORGANIZATION_MANAGER,
            UserRole.SHELTER_MANAGER,
            UserRole.FIELD_WORKER,
        )
    ),
    db: Session = Depends(get_db),
) -> ServiceRequestResponse:
    req = db.get(ServiceRequest, request_id)
    if req is None:
        raise AppError(
            "Service request not found.",
            status_code=status.HTTP_404_NOT_FOUND,
            code="not_found",
        )
    enforce_organization_access(current_user, req.organization_id)
    if payload.status is not None:
        req.status = payload.status.value
    if payload.assigned_to_user_id is not None:
        req.assigned_to_user_id = payload.assigned_to_user_id
    if payload.resolution_notes is not None:
        req.resolution_notes = payload.resolution_notes
    req.updated_at = utc_now()

    write_audit_log(
        db,
        action="service_request_updated",
        entity_type="service_request",
        entity_id=req.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=req.organization_id,
        metadata={"status": req.status},
    )
    db.commit()
    db.refresh(req)
    return ServiceRequestResponse.model_validate(req)
