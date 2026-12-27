"""Primary-backend authentication bridge and organization-level RBAC enforcement.

IMPORTANT:
AccessBridge MUST NOT maintain a second independent user system for OCR.
In production, mount `create_ocr_router(...)` with the primary AccessBridge
backend's verified authentication dependency via `adapt_primary_auth_dependency`
so every request carries the primary backend's verified user, role, and
organization context.
"""

import base64
import hashlib
import hmac
import json
import time
from dataclasses import dataclass
from typing import Any, Callable

from fastapi import Depends, Header, HTTPException, status

from .config import Settings

ALLOWED_OCR_ROLES: frozenset[str] = frozenset(
    {
        "super_admin",
        "organization_manager",
        "shelter_manager",
        "field_worker",
    }
)


@dataclass(frozen=True)
class VerifiedActorContext:
    """Verified user & organization context supplied by the primary AccessBridge backend."""

    user_id: str
    organization_id: str
    role: str

    @property
    def is_super_admin(self) -> bool:
        return self.role == "super_admin"


# Backwards-compatible alias preserved for existing test imports.
AuthContext = VerifiedActorContext


def enforce_ocr_role(actor: VerifiedActorContext) -> VerifiedActorContext:
    """Enforces that only authorized staff roles may execute OCR workflows."""
    normalized_role = actor.role.strip().lower()
    if normalized_role not in ALLOWED_OCR_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Role is not authorized to perform OCR document import operations.",
        )
    if not actor.user_id.strip() or not actor.organization_id.strip():
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Verified actor context is missing user_id or organization_id.",
        )
    return VerifiedActorContext(
        user_id=actor.user_id.strip(),
        organization_id=actor.organization_id.strip(),
        role=normalized_role,
    )


def enforce_organization_access(
    auth: VerifiedActorContext,
    target_organization_id: str,
) -> None:
    """Restricts document and job access strictly to the owning organization."""
    if auth.is_super_admin:
        return
    if auth.organization_id != target_organization_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied: document belongs to another organization.",
        )


def adapt_primary_auth_dependency(
    primary_get_current_user: Callable[..., Any],
    *,
    extract_actor: Callable[[Any], VerifiedActorContext] | None = None,
) -> Callable[..., VerifiedActorContext]:
    """Adapts the primary AccessBridge backend's auth dependency into OCR routes.

    Example (main FastAPI backend):
        ocr_auth = adapt_primary_auth_dependency(get_current_verified_user)
        app.include_router(create_ocr_router(service=ocr_service, auth_dependency=ocr_auth))
    """

    def _default_extract(principal: Any) -> VerifiedActorContext:
        if isinstance(principal, VerifiedActorContext):
            return principal
        if isinstance(principal, dict):
            return VerifiedActorContext(
                user_id=str(principal.get("id") or principal.get("user_id") or ""),
                organization_id=str(
                    principal.get("organization_id") or principal.get("org_id") or ""
                ),
                role=str(principal.get("role") or ""),
            )
        return VerifiedActorContext(
            user_id=str(
                getattr(principal, "id", None)
                or getattr(principal, "user_id", None)
                or ""
            ),
            organization_id=str(
                getattr(principal, "organization_id", None)
                or getattr(principal, "org_id", None)
                or ""
            ),
            role=str(getattr(principal, "role", "") or ""),
        )

    mapper = extract_actor or _default_extract

    def _dependency(
        principal: Any = Depends(primary_get_current_user),
    ) -> VerifiedActorContext:
        return enforce_ocr_role(mapper(principal))

    return _dependency


# --- Test / Local Development Token Helpers (Disabled by Default in Production) ---


def create_signed_token(
    *,
    user_id: str,
    organization_id: str,
    role: str,
    secret: str,
    ttl_seconds: int = 3600,
) -> str:
    """Creates a signed test/dev Bearer token for local harness & pytest suites."""
    if not secret:
        raise ValueError("A non-empty secret is required to sign a test token.")
    payload = {
        "sub": user_id,
        "org_id": organization_id,
        "role": role,
        "exp": int(time.time()) + ttl_seconds,
    }
    raw = json.dumps(payload, separators=(",", ":"), sort_keys=True).encode("utf-8")
    encoded = base64.urlsafe_b64encode(raw).decode("ascii").rstrip("=")
    sig = hmac.new(
        secret.encode("utf-8"), encoded.encode("ascii"), hashlib.sha256
    ).digest()
    encoded_sig = base64.urlsafe_b64encode(sig).decode("ascii").rstrip("=")
    return f"ab1.{encoded}.{encoded_sig}"


def verify_signed_token(token: str, *, secret: str) -> VerifiedActorContext:
    parts = token.strip().split(".")
    if len(parts) != 3 or parts[0] != "ab1":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid bearer token format.",
        )

    _, encoded_payload, provided_sig = parts
    expected_digest = hmac.new(
        secret.encode("utf-8"),
        encoded_payload.encode("ascii"),
        hashlib.sha256,
    ).digest()
    expected_sig = (
        base64.urlsafe_b64encode(expected_digest).decode("ascii").rstrip("=")
    )

    if not hmac.compare_digest(provided_sig, expected_sig):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid bearer token signature.",
        )

    padded = encoded_payload + "=" * (-len(encoded_payload) % 4)
    try:
        data = json.loads(
            base64.urlsafe_b64decode(padded.encode("ascii")).decode("utf-8")
        )
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Malformed bearer token payload.",
        ) from exc

    exp = data.get("exp")
    if not isinstance(exp, int) or exp < int(time.time()):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Bearer token has expired.",
        )

    actor = VerifiedActorContext(
        user_id=str(data.get("sub") or ""),
        organization_id=str(data.get("org_id") or ""),
        role=str(data.get("role") or ""),
    )
    return enforce_ocr_role(actor)


def build_auth_dependency(
    settings: Settings,
) -> Callable[..., VerifiedActorContext]:
    """Dev/test fallback dependency — refuses requests unless explicitly enabled."""

    def _require_auth(
        authorization: str | None = Header(default=None, alias="Authorization"),
    ) -> VerifiedActorContext:
        if not settings.allow_dev_token_auth or not settings.auth_secret:
            raise HTTPException(
                status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
                detail=(
                    "Primary AccessBridge authentication dependency is not wired. "
                    "Mount create_ocr_router with the main backend auth dependency."
                ),
            )
        if not authorization or not authorization.lower().startswith("bearer "):
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Authorization Bearer token is required.",
            )
        token = authorization[7:].strip()
        if not token:
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Authorization Bearer token is empty.",
            )
        return verify_signed_token(token, secret=settings.auth_secret)

    return _require_auth
