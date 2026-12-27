"""Signed short-lived QR token issuance and field verification endpoints."""

from __future__ import annotations

import uuid
from datetime import timezone

from fastapi import APIRouter, Depends, status
from sqlalchemy import select
from sqlalchemy.orm import Session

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
from ...core.security import (
    create_signed_qr_token,
    hash_token,
    utc_now,
    verify_signed_qr_token,
)
from ...models.beneficiary import Beneficiary
from ...models.enums import UserRole
from ...models.system import QrToken
from ...models.user import User
from ...schemas.system import (
    QrTokenIssueRequest,
    QrTokenResponse,
    QrVerifyRequest,
    QrVerifyResponse,
)

router = APIRouter(tags=["QR Verification"])


def _issue_for_beneficiary(
    db: Session,
    *,
    beneficiary: Beneficiary,
    current_user: User,
    settings: Settings,
) -> QrTokenResponse:
    token, jti, expires_at = create_signed_qr_token(
        beneficiary_id=beneficiary.id,
        beneficiary_reference=beneficiary.reference_code,
        organization_id=beneficiary.organization_id,
        settings=settings,
    )
    record = QrToken(
        id=f"qrt-{uuid.uuid4().hex[:14]}",
        jti=jti,
        beneficiary_id=beneficiary.id,
        organization_id=beneficiary.organization_id,
        issued_by_user_id=current_user.id,
        token_hash=hash_token(token),
        expires_at=expires_at,
    )
    db.add(record)
    write_audit_log(
        db,
        action="qr_token_issued",
        entity_type="qr_token",
        entity_id=record.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=beneficiary.organization_id,
        metadata={"beneficiary_id": beneficiary.id},
    )
    db.commit()
    return QrTokenResponse(
        token=token,
        jti=jti,
        beneficiary_id=beneficiary.id,
        beneficiary_reference=beneficiary.reference_code,
        expires_at=expires_at,
    )


@router.get("/qr/beneficiary-token", response_model=QrTokenResponse)
def get_my_beneficiary_qr_token(
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> QrTokenResponse:
    beneficiary = db.scalar(select(Beneficiary).where(Beneficiary.user_id == current_user.id))
    if beneficiary is None:
        raise AppError(
            "No beneficiary profile linked to this account.",
            status_code=status.HTTP_404_NOT_FOUND,
            code="beneficiary_not_found",
        )
    return _issue_for_beneficiary(
        db, beneficiary=beneficiary, current_user=current_user, settings=settings
    )


@router.post("/qr/token", response_model=QrTokenResponse, status_code=status.HTTP_201_CREATED)
def issue_qr_token(
    payload: QrTokenIssueRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> QrTokenResponse:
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
    else:
        beneficiary = db.scalar(select(Beneficiary).where(Beneficiary.user_id == current_user.id))
        if beneficiary is None:
            raise AppError(
                "beneficiary_id is required.",
                status_code=status.HTTP_400_BAD_REQUEST,
                code="beneficiary_id_required",
            )
    return _issue_for_beneficiary(
        db, beneficiary=beneficiary, current_user=current_user, settings=settings
    )


@router.post("/qr/verify", response_model=QrVerifyResponse)
def verify_qr_token(
    payload: QrVerifyRequest,
    current_user: User = Depends(
        require_roles(
            UserRole.SUPER_ADMIN,
            UserRole.ORGANIZATION_MANAGER,
            UserRole.SHELTER_MANAGER,
            UserRole.FIELD_WORKER,
        )
    ),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> QrVerifyResponse:
    try:
        decoded = verify_signed_qr_token(payload.token, settings=settings)
    except ValueError as exc:
        raise AppError(
            str(exc),
            status_code=status.HTTP_400_BAD_REQUEST,
            code="invalid_qr_token",
        ) from exc

    stored = db.scalar(
        select(QrToken).where(
            QrToken.jti == str(decoded["jti"]),
            QrToken.token_hash == hash_token(payload.token),
        )
    )
    now = utc_now()
    if stored is None or stored.revoked_at is not None:
        raise AppError(
            "QR token is unknown or has been revoked.",
            status_code=status.HTTP_404_NOT_FOUND,
            code="qr_token_not_found",
        )

    exp = stored.expires_at
    if exp.tzinfo is None:
        exp = exp.replace(tzinfo=timezone.utc)
    if exp <= now:
        raise AppError(
            "QR token has expired.",
            status_code=status.HTTP_400_BAD_REQUEST,
            code="qr_token_expired",
        )

    beneficiary = db.get(Beneficiary, stored.beneficiary_id)
    if beneficiary is None:
        raise AppError(
            "Beneficiary associated with QR token no longer exists.",
            status_code=status.HTTP_404_NOT_FOUND,
            code="beneficiary_not_found",
        )
    enforce_organization_access(current_user, beneficiary.organization_id)

    if payload.mark_used:
        stored.used_at = now
    write_audit_log(
        db,
        action="qr_token_verified",
        entity_type="qr_token",
        entity_id=stored.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=beneficiary.organization_id,
        metadata={"beneficiary_id": beneficiary.id, "mark_used": payload.mark_used},
    )
    db.commit()

    return QrVerifyResponse(
        valid=True,
        beneficiary_id=beneficiary.id,
        beneficiary_reference=beneficiary.reference_code,
        full_name=beneficiary.full_name,
        shelter_id=beneficiary.shelter_id,
        organization_id=beneficiary.organization_id,
        expires_at=exp,
        verified_at=now,
    )
