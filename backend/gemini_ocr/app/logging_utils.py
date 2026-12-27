"""Privacy-preserving structured logging helpers.

POLICY: Never include uploaded document contents, extracted Arabic/English
names, phone numbers, beneficiary references, or API keys in log output.
"""

from __future__ import annotations

import json
import logging
from typing import Any

SAFE_LOG_FIELDS: frozenset[str] = frozenset(
    {
        "event",
        "job_id",
        "record_id",
        "organization_id",
        "actor_role",
        "mime_type",
        "size_bytes",
        "document_type",
        "record_count",
        "duplicate_count",
        "status",
        "model",
        "latency_ms",
        "error_code",
        "purged_count",
        "attempt",
    }
)


def get_safe_logger(name: str = "accessbridge.gemini_ocr") -> logging.Logger:
    logger = logging.getLogger(name)
    if not logger.handlers:
        handler = logging.StreamHandler()
        handler.setFormatter(logging.Formatter("%(asctime)s %(levelname)s %(message)s"))
        logger.addHandler(handler)
        logger.setLevel(logging.INFO)
    return logger


def log_safe_event(
    logger: logging.Logger,
    level: int,
    event: str,
    **metadata: Any,
) -> dict[str, Any]:
    """Emits a JSON log entry strictly filtered to non-PII operational metadata."""
    sanitized: dict[str, Any] = {"event": event}
    for key, value in metadata.items():
        if key in SAFE_LOG_FIELDS and value is not None:
            sanitized[key] = value
    logger.log(level, json.dumps(sanitized, ensure_ascii=True, sort_keys=True))
    return sanitized
