"""Organization-scoped Bearer token authentication and RBAC authorization."""

import base64
import hashlib
import hmac
import json
import time
from dataclasses import dataclass
from typing import Callable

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
class AuthContext:
    user_id: str
    organization_id: str
    role: str

    @property
    def is_super_admin(self) -> bool:
        return self.role == "super_admin"


def create_signed_token(
    *,
    user_id: str,
    organization_id: str,
    role: str,
    secret: str,
    ttl_seconds: int = 3600,
) -> str:
    """Creates a compact HMAC-SHA256 bearer token compatible with AccessBridge auth."""
    payload = {
        "sub": user_id,
        "org_id": organization_id,
        "role": role,
        "exp": int(time.time()) + ttl_seconds,
    }
    raw = json.dumps(payload, separators=(",", ":"), sort_keys=True).encode("utf-8")
    encoded = base64.urlsafe_b64encode(raw).decode("ascii").rstrip("=")
    sig = hmac.new(secret.encode("utf-8"), encoded.encode("ascii"), hashlib.sha256).digest()
    encoded_sig = base64.urlsafe_b64encode(sig).decode("ascii").rstrip("=")
    return f"ab1.{encoded}.{encoded_sig}"


def verify_signed_token(token: str, *, secret: str) -> AuthContext:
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
    expected_sig = base64.urlsafe_b64encode(expected_digest).decode("ascii").rstrip("=")

    if not hmac.compare_digest(provided_sig, expected_sig):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid bearer token signature.",
        )

    padded = encoded_payload + "=" * (-len(encoded_payload) % 4)
    try:
        data = json.loads(base64.urlsafe_b64decode(padded.encode("ascii")).decode("utf-8"))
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

    user_id = str(data.get("sub") or "").strip()
    org_id = str(data.get("org_id") or "").strip()
    role = str(data.get("role") or "").strip().lower()
    if not user_id or not org_id or not role:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Bearer token missing required identity claims.",
        )

    if role not in ALLOWED_OCR_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Role is not authorized to perform OCR document import operations.",
        )

    return AuthContext(user_id=user_id, organization_id=org_id, role=role)


def build_auth_dependency(
    settings: Settings,
) -> Callable[..., AuthContext]:
    def _require_auth(
        authorization: str | None = Header(default=None, alias="Authorization"),
    ) -> AuthContext:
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


def enforce_organization_access(auth: AuthContext, target_organization_id: str) -> None:
    """Restricts document and job access strictly to the owning organization."""
    if auth.is_super_admin:
        return
    if auth.organization_id != target_organization_id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Access denied: document belongs to another organization.",
        )
