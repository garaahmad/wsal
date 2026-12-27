"""FastAPI production application factory for AccessBridge Backend."""

from __future__ import annotations

import logging
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import Engine

from . import models as _models  # noqa: F401 - register ORM models
from .api.router import api_v1_router
from .api.v1.health import router as health_router
from .core.config import Settings
from .core.database import Base, build_engine, build_session_factory
from .core.exceptions import register_exception_handlers
from .core.logging_utils import get_safe_logger, log_safe_event
from .services.gemini_ocr_service import DocumentExtractor, GoogleGeminiDocumentExtractor
from .services.ocr_workflow_service import OcrWorkflowService


def create_app(
    *,
    settings: Settings | None = None,
    engine: Engine | None = None,
    gemini_extractor: DocumentExtractor | None = None,
    auto_create_tables: bool = False,
) -> FastAPI:
    cfg = settings or Settings.from_env()
    cfg.validate_for_runtime()

    logger = get_safe_logger("accessbridge.backend")
    logger.setLevel(getattr(logging, cfg.log_level, logging.INFO))

    db_engine = engine or build_engine(cfg.database_url)
    session_factory = build_session_factory(db_engine)
    extractor: DocumentExtractor = gemini_extractor or GoogleGeminiDocumentExtractor(
        cfg, logger=get_safe_logger("accessbridge.gemini_ocr")
    )
    ocr_workflow = OcrWorkflowService(cfg)

    if auto_create_tables:
        Base.metadata.create_all(bind=db_engine)

    @asynccontextmanager
    async def lifespan(application: FastAPI) -> AsyncIterator[None]:
        log_safe_event(
            logger,
            logging.INFO,
            "backend_startup",
            status=cfg.app_env,
            model=extractor.model_name,
        )
        try:
            yield
        finally:
            log_safe_event(logger, logging.INFO, "backend_shutdown", status="graceful")
            if engine is None:
                db_engine.dispose()

    app = FastAPI(
        title=cfg.app_name,
        version="1.0.0",
        description=(
            "AccessBridge Production Backend — PostgreSQL, SQLAlchemy, Alembic, "
            "JWT RBAC, humanitarian coordination workflows, and Google Gemini "
            "Document Intelligence."
        ),
        lifespan=lifespan,
    )

    app.state.settings = cfg
    app.state.engine = db_engine
    app.state.session_factory = session_factory
    app.state.gemini_extractor = extractor
    app.state.ocr_workflow = ocr_workflow

    app.add_middleware(
        CORSMiddleware,
        allow_origins=list(cfg.cors_origins),
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    register_exception_handlers(app)

    app.include_router(health_router)
    app.include_router(api_v1_router)

    return app


app = create_app()
