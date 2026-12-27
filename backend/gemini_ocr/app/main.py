"""Thin FastAPI assembly wrapping the reusable Gemini OCR router and service.

For production unification into the primary AccessBridge backend, import
`GeminiOcrService`, `PostgresOcrRepository`, `adapt_primary_auth_dependency`,
and `create_ocr_router` directly rather than deploying a standalone database.
"""

from typing import Callable

from fastapi import FastAPI

from .auth import VerifiedActorContext, build_auth_dependency
from .config import Settings
from .gemini_client import DocumentExtractor, GoogleGeminiDocumentExtractor
from .logging_utils import get_safe_logger
from .persistence import OcrPersistencePort
from .router import create_ocr_router
from .service import GeminiOcrService
from .storage import OcrStorageRepository


def create_app(
    *,
    settings: Settings | None = None,
    extractor: DocumentExtractor | None = None,
    storage: OcrPersistencePort | None = None,
    auth_dependency: Callable[..., VerifiedActorContext] | None = None,
) -> FastAPI:
    cfg = settings or Settings.from_env()
    logger = get_safe_logger()
    persistence: OcrPersistencePort = storage or OcrStorageRepository(cfg)
    ai_extractor: DocumentExtractor = extractor or GoogleGeminiDocumentExtractor(
        cfg, logger=logger
    )
    service = GeminiOcrService(
        settings=cfg,
        extractor=ai_extractor,
        persistence=persistence,
        logger=logger,
    )
    effective_auth = auth_dependency or build_auth_dependency(cfg)

    app = FastAPI(
        title="AccessBridge Gemini AI Document Intelligence API",
        version="1.1.0",
    )

    @app.get("/health")
    async def health() -> dict[str, str]:
        return {
            "status": "ok",
            "model": service.model_name,
        }

    app.include_router(
        create_ocr_router(
            service=service,
            auth_dependency=effective_auth,
        )
    )
    return app


app = create_app()
