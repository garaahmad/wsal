"""Super Admin governance, confidential complaint queue, verification, and audit endpoints."""

from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, Query, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from ...core.audit import write_audit_log
from ...core.dependencies import get_db, require_roles
from ...core.exceptions import AppError
from ...core.security import utc_now
from ...models.enums import ComplaintStatus, OrganizationStatus, UserRole
from ...models.organization import Organization, Shelter
from ...models.support import Complaint
from ...models.system import AuditLog
from ...models.user import User
from ...schemas.auth import UserResponse
from ...schemas.common import PaginatedResponse
from ...schemas.organization import OrganizationResponse, OrganizationStatusUpdate
from ...schemas.support import ComplaintAdminResponse, ComplaintStatusUpdateRequest
from ...schemas.system import AuditLogResponse

router = APIRouter(tags=["Super Admin Governance"])


@router.get("/admin/dashboard")
def admin_dashboard(
    _admin: User = Depends(require_roles(UserRole.SUPER_ADMIN)),
    db: Session = Depends(get_db),
) -> dict[str, Any]:
    return {
        "active_organizations": db.scalar(
            select(func.count(Organization.id)).where(
                Organization.status == OrganizationStatus.ACTIVE.value
            )
        )
        or 0,
        "active_shelters": db.scalar(
            select(func.count(Shelter.id)).where(Shelter.is_active.is_(True))
        )
        or 0,
        "pending_user_verifications": db.scalar(
            select(func.count(User.id)).where(User.is_verified.is_(False))
        )
        or 0,
        "open_confidential_complaints": db.scalar(
            select(func.count(Complaint.id)).where(
                Complaint.status.in_(
                    [ComplaintStatus.SUBMITTED.value, ComplaintStatus.UNDER_REVIEW.value]
                )
            )
        )
        or 0,
        "total_audit_events": db.scalar(select(func.count(AuditLog.id))) or 0,
    }


@router.get(
    "/admin/complaints/confidential",
    response_model=PaginatedResponse[ComplaintAdminResponse],
)
def list_confidential_complaints(
    status_filter: ComplaintStatus | None = Query(default=None, alias="status"),
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    _admin: User = Depends(require_roles(UserRole.SUPER_ADMIN)),
    db: Session = Depends(get_db),
) -> PaginatedResponse[ComplaintAdminResponse]:
    """Strictly restricted to SUPER_ADMIN for whistleblower & protection privacy."""
    stmt = select(Complaint)
    if status_filter is not None:
        stmt = stmt.where(Complaint.status == status_filter.value)
    total = db.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    rows = db.scalars(
        stmt.order_by(Complaint.created_at.desc()).offset(offset).limit(limit)
    ).all()
    return PaginatedResponse(
        items=[ComplaintAdminResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )


@router.patch("/admin/complaints/{complaint_id}", response_model=ComplaintAdminResponse)
def update_complaint_status(
    complaint_id: str,
    payload: ComplaintStatusUpdateRequest,
    admin: User = Depends(require_roles(UserRole.SUPER_ADMIN)),
    db: Session = Depends(get_db),
) -> ComplaintAdminResponse:
    complaint = db.get(Complaint, complaint_id)
    if complaint is None:
        raise AppError("Complaint not found.", status_code=status.HTTP_404_NOT_FOUND, code="not_found")
    complaint.status = payload.status.value
    if payload.resolution_summary is not None:
        complaint.resolution_summary = payload.resolution_summary
    complaint.assigned_admin_id = admin.id
    complaint.updated_at = utc_now()

    write_audit_log(
        db,
        action="complaint_status_updated",
        entity_type="complaint",
        entity_id=complaint.id,
        actor_user_id=admin.id,
        actor_role=admin.role,
        metadata={"status": complaint.status},
    )
    db.commit()
    db.refresh(complaint)
    return ComplaintAdminResponse.model_validate(complaint)


@router.patch("/admin/organizations/{org_id}/status", response_model=OrganizationResponse)
def update_organization_status(
    org_id: str,
    payload: OrganizationStatusUpdate,
    admin: User = Depends(require_roles(UserRole.SUPER_ADMIN)),
    db: Session = Depends(get_db),
) -> OrganizationResponse:
    org = db.get(Organization, org_id)
    if org is None:
        raise AppError("Organization not found.", status_code=status.HTTP_404_NOT_FOUND, code="not_found")
    org.status = payload.status.value
    org.updated_at = utc_now()
    write_audit_log(
        db,
        action="organization_status_updated",
        entity_type="organization",
        entity_id=org.id,
        actor_user_id=admin.id,
        actor_role=admin.role,
        organization_id=org.id,
        metadata={"status": org.status},
    )
    db.commit()
    db.refresh(org)
    return OrganizationResponse.model_validate(org)


@router.patch("/admin/users/{user_id}/verify", response_model=UserResponse)
def verify_user_account(
    user_id: str,
    admin: User = Depends(require_roles(UserRole.SUPER_ADMIN)),
    db: Session = Depends(get_db),
) -> UserResponse:
    user = db.get(User, user_id)
    if user is None:
        raise AppError("User not found.", status_code=status.HTTP_404_NOT_FOUND, code="not_found")
    user.is_verified = True
    user.updated_at = utc_now()
    write_audit_log(
        db,
        action="user_verified",
        entity_type="user",
        entity_id=user.id,
        actor_user_id=admin.id,
        actor_role=admin.role,
        organization_id=user.organization_id,
    )
    db.commit()
    db.refresh(user)
    return UserResponse.from_orm_user(user)


@router.get("/admin/audit-logs", response_model=PaginatedResponse[AuditLogResponse])
def list_audit_logs(
    entity_type: str | None = None,
    limit: int = Query(default=50, ge=1, le=200),
    offset: int = Query(default=0, ge=0),
    _admin: User = Depends(require_roles(UserRole.SUPER_ADMIN)),
    db: Session = Depends(get_db),
) -> PaginatedResponse[AuditLogResponse]:
    stmt = select(AuditLog)
    if entity_type:
        stmt = stmt.where(AuditLog.entity_type == entity_type)
    total = db.scalar(select(func.count()).select_from(stmt.subquery())) or 0
    rows = db.scalars(
        stmt.order_by(AuditLog.created_at.desc()).offset(offset).limit(limit)
    ).all()
    return PaginatedResponse(
        items=[AuditLogResponse.model_validate(r) for r in rows],
        total=total,
        limit=limit,
        offset=offset,
    )
