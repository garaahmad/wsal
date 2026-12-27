"""Transactional audit logging helper writing to `audit_logs`."""

from __future__ import annotations

import uuid
from typing import Any

from sqlalchemy.orm import Session

from ..models.system import AuditLog

_DISALLOWED_AUDIT_KEYS = frozenset(
    {
        "password",
        "password_hash",
        "token",
        "access_token",
        "refresh_token",
        "gemini_api_key",
        "document_bytes",
        "phone_number",
    }
)


def write_audit_log(
    db: Session,
    *,
    action: str,
    entity_type: str,
    entity_id: str,
    actor_user_id: str | None = None,
    actor_role: str | None = None,
    organization_id: str | None = None,
    metadata: dict[str, Any] | None = None,
) -> AuditLog:
    safe_meta = {
        k: v
        for k, v in (metadata or {}).items()
        if k.lower() not in _DISALLOWED_AUDIT_KEYS
    }
    entry = AuditLog(
        id=f"aud-{uuid.uuid4().hex[:16]}",
        actor_user_id=actor_user_id,
        actor_role=actor_role,
        organization_id=organization_id,
        action=action,
        entity_type=entity_type,
        entity_id=entity_id,
        metadata_json=safe_meta,
    )
    db.add(entry)
    return entry
