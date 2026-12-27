"""Authentication and profile endpoints aligned 1-to-1 with Flutter Core."""

from __future__ import annotations

import uuid
from datetime import timezone

from fastapi import APIRouter, Depends, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from ...core.audit import write_audit_log
from ...core.config import Settings
from ...core.dependencies import get_current_user, get_db, get_settings
from ...core.exceptions import AppError
from ...core.security import (
    create_access_token,
    create_refresh_token,
    decode_jwt_token,
    hash_password,
    hash_token,
    utc_now,
    verify_password,
)
from ...models.enums import UserRole
from ...models.organization import Organization, Shelter
from ...models.user import RefreshToken, User
from ...schemas.auth import (
    AuthSessionResponse,
    AuthTokensResponse,
    CurrentUserResponse,
    LoginRequest,
    LogoutRequest,
    ProfileUpdateRequest,
    RefreshTokenRequest,
    RegisterRequest,
    UserResponse,
)
from ...schemas.common import MessageResponse

router = APIRouter(tags=["Authentication"])


def _issue_session_tokens(
    db: Session,
    *,
    user: User,
    settings: Settings,
) -> tuple[str, str, int, object, str]:
    access_token, access_expires_at, expires_in = create_access_token(
        user_id=user.id,
        role=user.role,
        organization_id=user.organization_id,
        shelter_id=user.shelter_id,
        settings=settings,
    )
    refresh_token, refresh_jti, refresh_expires_at = create_refresh_token(
        user_id=user.id,
        role=user.role,
        organization_id=user.organization_id,
        settings=settings,
    )
    db.add(
        RefreshToken(
            id=f"rt-{uuid.uuid4().hex[:14]}",
            user_id=user.id,
            jti=refresh_jti,
            token_hash=hash_token(refresh_token),
            expires_at=refresh_expires_at,
        )
    )
    return access_token, refresh_token, expires_in, access_expires_at, refresh_jti


@router.post(
    "/auth/register",
    response_model=AuthSessionResponse,
    status_code=status.HTTP_201_CREATED,
)
def register(
    payload: RegisterRequest,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> AuthSessionResponse:
    if payload.requested_role == UserRole.SUPER_ADMIN:
        raise AppError(
            "Self-registration as super_admin is strictly forbidden.",
            status_code=status.HTTP_403_FORBIDDEN,
            code="privileged_role_forbidden",
        )

    normalized_email = payload.email.strip().lower()
    existing = db.scalar(select(User).where(User.email == normalized_email))
    if existing is not None:
        raise AppError(
            "An account with this email address already exists.",
            status_code=status.HTTP_409_CONFLICT,
            code="email_already_registered",
        )

    if payload.organization_id and db.get(Organization, payload.organization_id) is None:
        raise AppError(
            "Referenced organization does not exist.",
            status_code=status.HTTP_400_BAD_REQUEST,
            code="invalid_organization",
        )
    if payload.shelter_id and db.get(Shelter, payload.shelter_id) is None:
        raise AppError(
            "Referenced shelter does not exist.",
            status_code=status.HTTP_400_BAD_REQUEST,
            code="invalid_shelter",
        )

    # Backend enforces authoritative verification flag (beneficiaries active immediately;
    # elevated operational staff accounts require admin verification).
    assigned_role = payload.requested_role
    is_verified = assigned_role == UserRole.BENEFICIARY

    user = User(
        id=f"usr-{uuid.uuid4().hex[:14]}",
        full_name=payload.full_name.strip(),
        email=normalized_email,
        password_hash=hash_password(payload.password),
        role=assigned_role.value,
        phone=payload.phone.strip() if payload.phone else None,
        organization_id=payload.organization_id,
        shelter_id=payload.shelter_id,
        is_verified=is_verified,
        is_active=True,
    )
    db.add(user)
    db.flush()

    access_token, refresh_token, expires_in, expires_at, _ = _issue_session_tokens(
        db, user=user, settings=settings
    )
    write_audit_log(
        db,
        action="user_registered",
        entity_type="user",
        entity_id=user.id,
        actor_user_id=user.id,
        actor_role=user.role,
        organization_id=user.organization_id,
        metadata={"role": user.role, "is_verified": user.is_verified},
    )
    db.commit()
    db.refresh(user)

    return AuthSessionResponse(
        user=UserResponse.from_orm_user(user),
        access_token=access_token,
        refresh_token=refresh_token,
        token_type="Bearer",
        expires_in=expires_in,
        expires_at=expires_at,
    )


@router.post("/auth/login", response_model=AuthSessionResponse)
def login(
    payload: LoginRequest,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> AuthSessionResponse:
    normalized_email = payload.email.strip().lower()
    user = db.scalar(select(User).where(User.email == normalized_email))
    if user is None or not verify_password(payload.password, user.password_hash):
        raise AppError(
            "Invalid email address or password.",
            status_code=status.HTTP_401_UNAUTHORIZED,
            code="invalid_credentials",
        )
    if not user.is_active:
        raise AppError(
            "This account has been deactivated. Contact an administrator.",
            status_code=status.HTTP_403_FORBIDDEN,
            code="account_disabled",
        )

    access_token, refresh_token, expires_in, expires_at, _ = _issue_session_tokens(
        db, user=user, settings=settings
    )
    write_audit_log(
        db,
        action="user_logged_in",
        entity_type="user",
        entity_id=user.id,
        actor_user_id=user.id,
        actor_role=user.role,
        organization_id=user.organization_id,
    )
    db.commit()
    db.refresh(user)

    return AuthSessionResponse(
        user=UserResponse.from_orm_user(user),
        access_token=access_token,
        refresh_token=refresh_token,
        token_type="Bearer",
        expires_in=expires_in,
        expires_at=expires_at,
    )


@router.post("/auth/refresh", response_model=AuthTokensResponse)
def refresh_tokens(
    payload: RefreshTokenRequest,
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> AuthTokensResponse:
    try:
        decoded = decode_jwt_token(
            payload.refresh_token,
            settings=settings,
            expected_type="refresh",
        )
    except ValueError as exc:
        raise AppError(
            str(exc),
            status_code=status.HTTP_401_UNAUTHORIZED,
            code="refresh_token_invalid",
        ) from exc

    token_hash = hash_token(payload.refresh_token)
    stored = db.scalar(
        select(RefreshToken).where(
            RefreshToken.token_hash == token_hash,
            RefreshToken.jti == str(decoded.get("jti")),
        )
    )
    now = utc_now()
    if stored is None or stored.revoked_at is not None:
        raise AppError(
            "Refresh token has been revoked or is unrecognized.",
            status_code=status.HTTP_401_UNAUTHORIZED,
            code="refresh_token_revoked",
        )

    exp = stored.expires_at
    if exp.tzinfo is None:
        exp = exp.replace(tzinfo=timezone.utc)
    if exp <= now:
        raise AppError(
            "Refresh token has expired.",
            status_code=status.HTTP_401_UNAUTHORIZED,
            code="refresh_token_expired",
        )

    user = db.get(User, stored.user_id)
    if user is None or not user.is_active:
        raise AppError(
            "Account is inactive.",
            status_code=status.HTTP_401_UNAUTHORIZED,
            code="account_inactive",
        )

    access_token, new_refresh_token, expires_in, expires_at, new_jti = _issue_session_tokens(
        db, user=user, settings=settings
    )
    stored.revoked_at = now
    stored.replaced_by_jti = new_jti
    db.commit()

    return AuthTokensResponse(
        access_token=access_token,
        refresh_token=new_refresh_token,
        token_type="Bearer",
        expires_in=expires_in,
        expires_at=expires_at,
    )


@router.post("/auth/logout", response_model=MessageResponse)
def logout(
    payload: LogoutRequest | None = None,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> MessageResponse:
    now = utc_now()
    if payload and payload.refresh_token:
        token_hash = hash_token(payload.refresh_token)
        stored = db.scalar(
            select(RefreshToken).where(
                RefreshToken.user_id == current_user.id,
                RefreshToken.token_hash == token_hash,
                RefreshToken.revoked_at.is_(None),
            )
        )
        if stored is not None:
            stored.revoked_at = now
    else:
        tokens = db.scalars(
            select(RefreshToken).where(
                RefreshToken.user_id == current_user.id,
                RefreshToken.revoked_at.is_(None),
            )
        ).all()
        for rt in tokens:
            rt.revoked_at = now

    write_audit_log(
        db,
        action="user_logged_out",
        entity_type="user",
        entity_id=current_user.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=current_user.organization_id,
    )
    db.commit()
    return MessageResponse(message="Signed out successfully.")


@router.get("/auth/me", response_model=CurrentUserResponse)
def get_me(current_user: User = Depends(get_current_user)) -> CurrentUserResponse:
    return CurrentUserResponse(user=UserResponse.from_orm_user(current_user))


@router.get("/profile", response_model=UserResponse)
def get_profile(current_user: User = Depends(get_current_user)) -> UserResponse:
    return UserResponse.from_orm_user(current_user)


@router.patch("/profile", response_model=UserResponse)
def update_profile(
    payload: ProfileUpdateRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
) -> UserResponse:
    if payload.full_name is not None:
        current_user.full_name = payload.full_name.strip()
    if payload.phone is not None:
        current_user.phone = payload.phone.strip() or None
    if payload.avatar_url is not None:
        current_user.avatar_url = payload.avatar_url.strip() or None
    current_user.updated_at = utc_now()

    write_audit_log(
        db,
        action="profile_updated",
        entity_type="user",
        entity_id=current_user.id,
        actor_user_id=current_user.id,
        actor_role=current_user.role,
        organization_id=current_user.organization_id,
    )
    db.commit()
    db.refresh(current_user)
    return UserResponse.from_orm_user(current_user)
