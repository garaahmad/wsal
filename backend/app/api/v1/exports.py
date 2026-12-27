"""Organization-scoped PDF export endpoints."""

from __future__ import annotations

from fastapi import APIRouter, Depends, Response
from sqlalchemy import select
from sqlalchemy.orm import Session

from ...core.audit import write_audit_log
from ...core.dependencies import enforce_organization_access, get_db, require_roles
from ...models.beneficiary import Beneficiary
from ...models.enums import UserRole
from ...models.operations import AidRecord
from ...models.user import User
from ...services.pdf_service import build_simple_pdf_report
from .analytics import _compute_statistics

router = APIRouter(tags=["PDF Exports"])


@router.get("/exports/aid-records.pdf")
def export_aid_records_pdf(
    current_user: User = Depends(
        require_roles(
            UserRole.SUPER_ADMIN,
            UserRole.ORGANIZATION_MANAGER,
            UserRole.SHELTER_MANAGER,
            UserRole.FIELD_WORKER,
        )
    ),
    db: Session = Depends(get_db),
) -> Response:
    enforce_organization_access(current_user, current_user.organization_id)
    stmt = select(AidRecord)
    if current_user.role != UserRole.SUPER_ADMIN.value and current_user.organization_id:
        stmt = stmt.where(AidRecord.organization_id == current_user.organization_id)
    records = db.scalars(stmt.order_by(AidRecord.delivery_date.desc()).limit(250)).all()

    lines = [
        f"Scope: {'Global' if current_user.role == UserRole.SUPER_ADMIN.value else current_user.organization_id}",
        f"Total Aid Records Exported: {len(records)}",
        "",
        *[
            f"{r.reference_code} | {r.delivery_date.isoformat()} | {r.aid_category} | qty={r.quantity} {r.unit} | ben={r.beneficiary_id}"
            for r in records
        ],
    ]
    pdf_bytes = build_simple_pdf_report(title="Aid Distribution Ledger", lines=lines)

    write_audit_log(
        db,
        action="pdf_exported",
        entity_type="aid_record",
        entity_id="batch",
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=current_user.organization_id,
        metadata={"record_count": len(records), "export_type": "aid_records"},
    )
    db.commit()

    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={"Content-Disposition": 'attachment; filename="accessbridge-aid-records.pdf"'},
    )


@router.get("/exports/beneficiaries.pdf")
def export_beneficiaries_pdf(
    current_user: User = Depends(
        require_roles(
            UserRole.SUPER_ADMIN,
            UserRole.ORGANIZATION_MANAGER,
            UserRole.SHELTER_MANAGER,
        )
    ),
    db: Session = Depends(get_db),
) -> Response:
    enforce_organization_access(current_user, current_user.organization_id)
    stmt = select(Beneficiary)
    if current_user.role != UserRole.SUPER_ADMIN.value and current_user.organization_id:
        stmt = stmt.where(Beneficiary.organization_id == current_user.organization_id)
    rows = db.scalars(stmt.order_by(Beneficiary.created_at.desc()).limit(250)).all()

    lines = [
        f"Total Beneficiaries Exported: {len(rows)}",
        "",
        *[
            f"{b.reference_code} | verified={b.is_verified} | shelter={b.shelter_id or 'unassigned'} | org={b.organization_id or 'unassigned'}"
            for b in rows
        ],
    ]
    pdf_bytes = build_simple_pdf_report(title="Beneficiary Registry Summary", lines=lines)
    write_audit_log(
        db,
        action="pdf_exported",
        entity_type="beneficiary",
        entity_id="batch",
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=current_user.organization_id,
        metadata={"record_count": len(rows), "export_type": "beneficiaries"},
    )
    db.commit()
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={"Content-Disposition": 'attachment; filename="accessbridge-beneficiaries.pdf"'},
    )


@router.get("/exports/summary.pdf")
def export_summary_pdf(
    current_user: User = Depends(
        require_roles(
            UserRole.SUPER_ADMIN,
            UserRole.ORGANIZATION_MANAGER,
            UserRole.SHELTER_MANAGER,
        )
    ),
    db: Session = Depends(get_db),
) -> Response:
    stats = _compute_statistics(db, current_user=current_user)
    lines = [
        f"Scope: {stats.scope}",
        f"Organizations: {stats.organizations_count}",
        f"Shelters: {stats.shelters_count}",
        f"Beneficiaries: {stats.beneficiaries_count}",
        f"Families: {stats.families_count}",
        f"Open Needs: {stats.open_needs_count}",
        f"Fulfilled Needs: {stats.fulfilled_needs_count}",
        f"Service Requests: {stats.service_requests_count}",
        f"Aid Records: {stats.aid_records_count}",
        f"Open Duplicate Warnings: {stats.open_duplicate_warnings_count}",
    ]
    pdf_bytes = build_simple_pdf_report(title="Operational Statistics Summary", lines=lines)
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={"Content-Disposition": 'attachment; filename="accessbridge-summary.pdf"'},
    )
