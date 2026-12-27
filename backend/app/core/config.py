"""Environment-driven production configuration for AccessBridge Backend."""

from __future__ import annotations

import os
from dataclasses import dataclass, field
from pathlib import Path

_DEFAULT_DEV_JWT_SECRET = "accessbridge-dev-jwt-secret-change-before-production"
_DEFAULT_DEV_QR_SECRET = "accessbridge-dev-qr-secret-change-before-production"


def normalize_database_url(raw_url: str) -> str:
    """Normalizes Render/Heroku postgres:// URLs for SQLAlchemy 2.0 + psycopg3."""
    url = raw_url.strip()
    if url.startswith("postgres://"):
        return "postgresql+psycopg://" + url[len("postgres://") :]
    if url.startswith("postgresql://") and "+psycopg" not in url and "+psycopg2" not in url:
        return "postgresql+psycopg://" + url[len("postgresql://") :]
    return url


@dataclass(frozen=True)
class Settings:
    app_name: str = "AccessBridge API"
    app_env: str = "development"
    port: int = 8000
    log_level: str = "INFO"

    database_url: str = "sqlite:///./data/accessbridge_dev.db"

    jwt_secret_key: str = _DEFAULT_DEV_JWT_SECRET
    jwt_algorithm: str = "HS256"
    access_token_expire_minutes: int = 30
    refresh_token_expire_days: int = 14

    qr_signing_secret: str = _DEFAULT_DEV_QR_SECRET
    qr_token_ttl_minutes: int = 15

    cors_origins: tuple[str, ...] = (
        "http://localhost:3000",
        "http://10.0.2.2:8000",
    )

    gemini_api_key: str = ""
    gemini_model: str = "gemini-2.5-flash"
    gemini_timeout_seconds: float = 45.0
    gemini_max_retries: int = 2

    ocr_max_file_size_bytes: int = 15 * 1024 * 1024
    ocr_storage_dir: Path = Path("./data/private_uploads")
    ocr_retention_hours: int = 24
    ocr_require_explicit_consent: bool = True
    ocr_allowed_mime_types: frozenset[str] = field(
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

    allow_demo_seed: bool = False

    @property
    def is_production(self) -> bool:
        return self.app_env.lower() in {"prod", "production"}

    def validate_for_runtime(self) -> None:
        """Fail-fast validation preventing insecure production deployments."""
        if not self.database_url:
            raise RuntimeError("DATABASE_URL must be configured.")
        if self.is_production:
            if self.database_url.startswith("sqlite"):
                raise RuntimeError("Production requires PostgreSQL DATABASE_URL, not SQLite.")
            if self.jwt_secret_key == _DEFAULT_DEV_JWT_SECRET or len(self.jwt_secret_key) < 32:
                raise RuntimeError(
                    "JWT_SECRET_KEY must be set to a strong random value (>= 32 chars) in production."
                )
            if self.qr_signing_secret == _DEFAULT_DEV_QR_SECRET or len(self.qr_signing_secret) < 32:
                raise RuntimeError(
                    "QR_SIGNING_SECRET must be set to a strong random value (>= 32 chars) in production."
                )
            if "*" in self.cors_origins:
                raise RuntimeError("Wildcard CORS_ORIGINS ('*') is disallowed in production.")
            if self.allow_demo_seed:
                raise RuntimeError("ALLOW_DEMO_SEED must be false in production.")

    @classmethod
    def from_env(cls) -> "Settings":
        app_env = os.getenv("APP_ENV", "development").strip().lower() or "development"
        raw_db = os.getenv("DATABASE_URL", "").strip()
        if raw_db:
            db_url = normalize_database_url(raw_db)
        elif app_env in {"prod", "production"}:
            db_url = ""
        else:
            db_url = "sqlite:///./data/accessbridge_dev.db"

        raw_cors = os.getenv("CORS_ORIGINS", "http://localhost:3000,http://10.0.2.2:8000")
        cors = tuple(o.strip() for o in raw_cors.split(",") if o.strip())

        return cls(
            app_name=os.getenv("APP_NAME", "AccessBridge API").strip() or "AccessBridge API",
            app_env=app_env,
            port=int(os.getenv("PORT", "8000")),
            log_level=os.getenv("LOG_LEVEL", "INFO").strip().upper() or "INFO",
            database_url=db_url,
            jwt_secret_key=os.getenv("JWT_SECRET_KEY", _DEFAULT_DEV_JWT_SECRET).strip(),
            jwt_algorithm=os.getenv("JWT_ALGORITHM", "HS256").strip() or "HS256",
            access_token_expire_minutes=max(
                1, int(os.getenv("ACCESS_TOKEN_EXPIRE_MINUTES", "30"))
            ),
            refresh_token_expire_days=max(1, int(os.getenv("REFRESH_TOKEN_EXPIRE_DAYS", "14"))),
            qr_signing_secret=os.getenv("QR_SIGNING_SECRET", _DEFAULT_DEV_QR_SECRET).strip(),
            qr_token_ttl_minutes=max(1, int(os.getenv("QR_TOKEN_TTL_MINUTES", "15"))),
            cors_origins=cors,
            gemini_api_key=os.getenv("GEMINI_API_KEY", "").strip(),
            gemini_model=os.getenv("GEMINI_MODEL", "gemini-2.5-flash").strip()
            or "gemini-2.5-flash",
            gemini_timeout_seconds=max(1.0, float(os.getenv("GEMINI_TIMEOUT_SECONDS", "45"))),
            gemini_max_retries=max(0, int(os.getenv("GEMINI_MAX_RETRIES", "2"))),
            ocr_max_file_size_bytes=max(
                1024, int(os.getenv("OCR_MAX_FILE_SIZE_BYTES", str(15 * 1024 * 1024)))
            ),
            ocr_storage_dir=Path(os.getenv("OCR_STORAGE_DIR", "./data/private_uploads")),
            ocr_retention_hours=max(1, int(os.getenv("OCR_RETENTION_HOURS", "24"))),
            ocr_require_explicit_consent=os.getenv(
                "OCR_REQUIRE_EXPLICIT_CONSENT", "true"
            ).lower()
            not in {"0", "false", "no"},
            allow_demo_seed=os.getenv("ALLOW_DEMO_SEED", "false").lower() in {"1", "true", "yes"},
        )
