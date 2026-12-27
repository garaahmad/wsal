"""Backend-only configuration for AccessBridge Gemini Document Intelligence."""

from __future__ import annotations

import os
from dataclasses import dataclass, field
from pathlib import Path


@dataclass(frozen=True)
class Settings:
    """Environment-driven settings for the reusable Gemini OCR service module.

    SECURITY:
    - `gemini_api_key` is read exclusively from backend environment variables
      and MUST NEVER be exposed to Flutter clients or written to logs.
    - No hardcoded production auth secrets exist; production deployments inject
      the primary AccessBridge backend's verified auth dependency.
    """

    gemini_api_key: str = ""
    gemini_model: str = "gemini-2.5-flash"
    gemini_timeout_seconds: float = 45.0
    gemini_max_retries: int = 2
    max_file_size_bytes: int = 15 * 1024 * 1024  # 15 MB
    allowed_mime_types: frozenset[str] = field(
        default_factory=lambda: frozenset(
            {
                "image/jpeg",
                "image/jpg",
                "image/png",
                "image/webp",
                "image/heic",
                "image/heif",
                "application/pdf",
            }
        )
    )
    database_path: Path = Path("./data/accessbridge_ocr.db")
    private_storage_dir: Path = Path("./data/private_uploads")
    retention_hours: int = 24
    require_explicit_consent: bool = True
    # Production MUST inject the primary AccessBridge auth dependency.
    # Standalone dev token verification is disabled by default.
    allow_dev_token_auth: bool = False
    auth_secret: str = ""

    @classmethod
    def from_env(cls) -> "Settings":
        return cls(
            gemini_api_key=os.getenv("GEMINI_API_KEY", "").strip(),
            gemini_model=os.getenv("GEMINI_MODEL", "gemini-2.5-flash").strip()
            or "gemini-2.5-flash",
            gemini_timeout_seconds=max(
                1.0, float(os.getenv("GEMINI_TIMEOUT_SECONDS", "45"))
            ),
            gemini_max_retries=max(0, int(os.getenv("GEMINI_MAX_RETRIES", "2"))),
            max_file_size_bytes=max(
                1024, int(os.getenv("OCR_MAX_FILE_SIZE_BYTES", str(15 * 1024 * 1024)))
            ),
            database_path=Path(
                os.getenv("OCR_DATABASE_PATH", "./data/accessbridge_ocr.db")
            ),
            private_storage_dir=Path(
                os.getenv("OCR_STORAGE_DIR", "./data/private_uploads")
            ),
            retention_hours=max(1, int(os.getenv("OCR_RETENTION_HOURS", "24"))),
            require_explicit_consent=os.getenv(
                "OCR_REQUIRE_EXPLICIT_CONSENT", "true"
            ).lower()
            not in {"0", "false", "no"},
            allow_dev_token_auth=os.getenv("OCR_ALLOW_DEV_TOKEN_AUTH", "false").lower()
            in {"1", "true", "yes"},
            auth_secret=os.getenv("ACCESSBRIDGE_AUTH_SECRET", "").strip(),
        )
