"""Reusable AccessBridge Gemini AI Document Intelligence backend module."""

from .auth import (
    ALLOWED_OCR_ROLES,
    AuthContext,
    VerifiedActorContext,
    adapt_primary_auth_dependency,
    enforce_ocr_role,
    enforce_organization_access,
)
from .config import Settings
from .gemini_client import (
    DocumentExtractor,
    GeminiConfigurationError,
    GeminiExtractionError,
    GeminiInvalidJsonError,
    GeminiRateLimitError,
    GeminiTimeoutError,
    GeminiUpstreamApiError,
    GoogleGeminiDocumentExtractor,
)
from .persistence import OcrPersistencePort
from .postgres_repository import PostgresOcrRepository
from .router import create_ocr_router
from .service import GeminiOcrService, OcrDomainError
from .storage import OcrStorageRepository

SqliteOcrRepository = OcrStorageRepository

__all__ = [
    "ALLOWED_OCR_ROLES",
    "AuthContext",
    "DocumentExtractor",
    "GeminiConfigurationError",
    "GeminiExtractionError",
    "GeminiInvalidJsonError",
    "GeminiOcrService",
    "GeminiRateLimitError",
    "GeminiTimeoutError",
    "GeminiUpstreamApiError",
    "GoogleGeminiDocumentExtractor",
    "OcrDomainError",
    "OcrPersistencePort",
    "OcrStorageRepository",
    "PostgresOcrRepository",
    "Settings",
    "SqliteOcrRepository",
    "VerifiedActorContext",
    "adapt_primary_auth_dependency",
    "create_ocr_router",
    "enforce_ocr_role",
    "enforce_organization_access",
]
