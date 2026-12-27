"""Health and readiness check endpoints for Render and orchestrators."""

from __future__ import annotations

from fastapi import APIRouter, Depends, Request, status
from fastapi.responses import JSONResponse

from ...core.config import Settings
from ...core.database import check_database_health
from ...core.dependencies import get_settings
from ...schemas.common import HealthResponse

router = APIRouter(tags=["Health"])


@router.get("/health", response_model=HealthResponse)
def health(
    request: Request,
    settings: Settings = Depends(get_settings),
) -> HealthResponse:
    db_ok = check_database_health(request.app.state.engine)
    return HealthResponse(
        status="ok" if db_ok else "degraded",
        environment=settings.app_env,
        database="ok" if db_ok else "unavailable",
        gemini_model=settings.gemini_model,
        gemini_configured=bool(settings.gemini_api_key),
    )


@router.get("/health/ready", response_model=HealthResponse)
def readiness(
    request: Request,
    settings: Settings = Depends(get_settings),
) -> HealthResponse | JSONResponse:
    db_ok = check_database_health(request.app.state.engine)
    payload = HealthResponse(
        status="ready" if db_ok else "not_ready",
        environment=settings.app_env,
        database="ok" if db_ok else "unavailable",
        gemini_model=settings.gemini_model,
        gemini_configured=bool(settings.gemini_api_key),
    )
    if not db_ok:
        return JSONResponse(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            content=payload.model_dump(),
        )
    return payload
