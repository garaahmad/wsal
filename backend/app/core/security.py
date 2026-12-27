"""Password hashing, JWT access/refresh token signing, and signed QR token utilities."""

from __future__ import annotations

import hashlib
import hmac
import secrets
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any

import bcrypt
import jwt

from .config import Settings


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


def hash_password(password: str) -> str:
    salt = bcrypt.gensalt(rounds=12)
    return bcrypt.hashpw(password.encode("utf-8"), salt).decode("utf-8")


def verify_password(plain_password: str, password_hash: str) -> bool:
    try:
        return bcrypt.checkpw(plain_password.encode("utf-8"), password_hash.encode("utf-8"))
    except (ValueError, TypeError):
        return False


def hash_token(token: str) -> str:
    return hashlib.sha256(token.encode("utf-8")).hexdigest()


def generate_reference_code(prefix: str) -> str:
    year = utc_now().year
    suffix = secrets.token_hex(3).upper()
    return f"{prefix}-{year}-{suffix}"


def create_access_token(
    *,
    user_id: str,
    role: str,
    organization_id: str | None,
    shelter_id: str | None,
    settings: Settings,
) -> tuple[str, datetime, int]:
    now = utc_now()
    expires_delta = timedelta(minutes=settings.access_token_expire_minutes)
    expires_at = now + expires_delta
    payload: dict[str, Any] = {
        "sub": user_id,
        "role": role,
        "org_id": organization_id,
        "shelter_id": shelter_id,
        "type": "access",
        "jti": uuid.uuid4().hex,
        "iat": int(now.timestamp()),
        "exp": int(expires_at.timestamp()),
    }
    token = jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)
    return token, expires_at, int(expires_delta.total_seconds())


def create_refresh_token(
    *,
    user_id: str,
    role: str,
    organization_id: str | None,
    settings: Settings,
) -> tuple[str, str, datetime]:
    now = utc_now()
    expires_at = now + timedelta(days=settings.refresh_token_expire_days)
    jti = uuid.uuid4().hex
    payload: dict[str, Any] = {
        "sub": user_id,
        "role": role,
        "org_id": organization_id,
        "type": "refresh",
        "jti": jti,
        "iat": int(now.timestamp()),
        "exp": int(expires_at.timestamp()),
    }
    token = jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)
    return token, jti, expires_at


def decode_jwt_token(
    token: str,
    *,
    settings: Settings,
    expected_type: str,
) -> dict[str, Any]:
    try:
        payload = jwt.decode(
            token,
            settings.jwt_secret_key,
            algorithms=[settings.jwt_algorithm],
            options={"require": ["sub", "exp", "type", "jti"]},
        )
    except jwt.ExpiredSignatureError as exc:
        raise ValueError("Token has expired.") from exc
    except jwt.InvalidTokenError as exc:
        raise ValueError("Invalid authentication token.") from exc

    if payload.get("type") != expected_type:
        raise ValueError(f"Expected {expected_type} token.")
    return payload


def create_signed_qr_token(
    *,
    beneficiary_id: str,
    beneficiary_reference: str,
    organization_id: str | None,
    settings: Settings,
) -> tuple[str, str, datetime]:
    now = utc_now()
    expires_at = now + timedelta(minutes=settings.qr_token_ttl_minutes)
    jti = f"qr-{uuid.uuid4().hex[:16]}"
    payload: dict[str, Any] = {
        "sub": beneficiary_id,
        "ref": beneficiary_reference,
        "org_id": organization_id,
        "type": "qr",
        "jti": jti,
        "iat": int(now.timestamp()),
        "exp": int(expires_at.timestamp()),
    }
    token = jwt.encode(payload, settings.qr_signing_secret, algorithm="HS256")
    return token, jti, expires_at


def verify_signed_qr_token(token: str, *, settings: Settings) -> dict[str, Any]:
    try:
        payload = jwt.decode(
            token,
            settings.qr_signing_secret,
            algorithms=["HS256"],
            options={"require": ["sub", "ref", "exp", "type", "jti"]},
        )
    except jwt.ExpiredSignatureError as exc:
        raise ValueError("QR token has expired.") from exc
    except jwt.InvalidTokenError as exc:
        raise ValueError("Invalid or tampered QR token.") from exc

    if payload.get("type") != "qr":
        raise ValueError("Invalid QR token type.")
    return payload


def hash_identifier(raw_value: str, *, secret: str) -> str:
    """One-way keyed hash for sensitive identifiers (e.g. national IDs)."""
    return hmac.new(
        secret.encode("utf-8"),
        raw_value.strip().encode("utf-8"),
        hashlib.sha256,
    ).hexdigest()
