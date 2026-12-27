"""FastAPI dependencies for DB sessions, JWT authentication, RBAC, and org isolation."""

from __future__ import annotations

from collections.abc import Callable, Generator

from fastapi import Depends, Header, Request, status
from sqlalchemy.orm import Session

from ..models.enums import UserRole
from ..models.user import User
from .config import Settings
from .exceptions import AppError
from .security import decode_jwt_token


def get_settings(request: Request) -> Settings:
    return request.app.state.settings


def get_db(request: Request) -> Generator[Session, None, None]:
    session_factory = request.app.state.session_factory
    db: Session = session_factory()
    try:
        yield db
    finally:
        db.close()


def _extract_bearer_token(authorization: str | None) -> str:
    if not authorization or not authorization.lower().startswith("bearer "):
        raise AppError(
            "Authorization Bearer token is required.",
            status_code=status.HTTP_401_UNAUTHORIZED,
            code="unauthorized",
        )
    token = authorization[7:].strip()
    if not token:
        raise AppError(
            "Authorization Bearer token is empty.",
            status_code=status.HTTP_401_UNAUTHORIZED,
            code="unauthorized",
        )
    return token


def get_current_user(
    authorization: str | None = Header(default=None, alias="Authorization"),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> User:
    token = _extract_bearer_token(authorization)
    try:
        payload = decode_jwt_token(token, settings=settings, expected_type="access")
    except ValueError as exc:
        raise AppError(
            str(exc),
            status_code=status.HTTP_401_UNAUTHORIZED,
            code="token_invalid",
        ) from exc

    user_id = str(payload.get("sub") or "").strip()
    user = db.get(User, user_id)
    if user is None or not user.is_active:
        raise AppError(
            "Authenticated account is unavailable or inactive.",
            status_code=status.HTTP_401_UNAUTHORIZED,
            code="account_inactive",
        )
    if user.role != UserRole.BENEFICIARY.value and not user.is_verified:
        raise AppError("Staff account requires administrator verification.",
                       status_code=403, code="account_unverified")
    return user


def get_optional_current_user(
    authorization: str | None = Header(default=None, alias="Authorization"),
    db: Session = Depends(get_db),
    settings: Settings = Depends(get_settings),
) -> User | None:
    if not authorization:
        return None
    return get_current_user(authorization=authorization, db=db, settings=settings)


def require_roles(*allowed_roles: UserRole) -> Callable[..., User]:
    allowed_values = {r.value for r in allowed_roles}

    def _checker(current_user: User = Depends(get_current_user)) -> User:
        if current_user.role not in allowed_values:
            raise AppError(
                "You do not have permission to perform this action.",
                status_code=status.HTTP_403_FORBIDDEN,
                code="forbidden",
            )
        return current_user

    return _checker


def enforce_organization_access(
    current_user: User,
    target_organization_id: str | None,
    *,
    allow_unscoped: bool = False,
) -> None:
    """Enforces strict multi-organization isolation on every org-owned resource."""
    if current_user.role == UserRole.SUPER_ADMIN.value:
        return
    if target_organization_id is None:
        if allow_unscoped:
            return
        raise AppError(
            "Resource is not assigned to an organization accessible by this account.",
            status_code=status.HTTP_403_FORBIDDEN,
            code="organization_access_denied",
        )
    if current_user.organization_id != target_organization_id:
        raise AppError(
            "Access denied: resource belongs to another organization.",
            status_code=status.HTTP_403_FORBIDDEN,
            code="organization_access_denied",
        )
