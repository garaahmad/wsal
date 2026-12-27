"""Standardized API error responses compatible with Flutter Core's ErrorMapper."""

from __future__ import annotations

from typing import Any

from fastapi import FastAPI, HTTPException, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse


class AppError(Exception):
    """Domain error with explicit HTTP status, error code, and optional field errors."""

    def __init__(
        self,
        message: str,
        *,
        status_code: int = status.HTTP_400_BAD_REQUEST,
        code: str = "bad_request",
        field_errors: dict[str, list[str]] | None = None,
        detail: Any | None = None,
    ) -> None:
        super().__init__(message)
        self.message = message
        self.status_code = status_code
        self.code = code
        self.field_errors = field_errors or {}
        self.detail = detail if detail is not None else message


def _default_code_for_status(status_code: int) -> str:
    return {
        400: "bad_request",
        401: "unauthorized",
        403: "forbidden",
        404: "not_found",
        409: "conflict",
        413: "payload_too_large",
        415: "unsupported_media_type",
        422: "validation_error",
        429: "rate_limited",
        502: "upstream_error",
        503: "service_unavailable",
        504: "gateway_timeout",
    }.get(status_code, "server_error" if status_code >= 500 else f"http_{status_code}")


def register_exception_handlers(app: FastAPI) -> None:
    @app.exception_handler(AppError)
    async def _handle_app_error(_request: Request, exc: AppError) -> JSONResponse:
        body: dict[str, Any] = {
            "code": exc.code,
            "message": exc.message,
            "detail": exc.detail,
        }
        if exc.field_errors:
            body["errors"] = exc.field_errors
        return JSONResponse(status_code=exc.status_code, content=body)

    @app.exception_handler(HTTPException)
    async def _handle_http_exception(_request: Request, exc: HTTPException) -> JSONResponse:
        detail = exc.detail
        code = _default_code_for_status(exc.status_code)
        if isinstance(detail, dict):
            code = str(detail.get("code") or code)
            message = str(detail.get("message") or detail.get("detail") or "Request failed.")
            body: dict[str, Any] = {
                "code": code,
                "message": message,
                "detail": detail,
            }
            if isinstance(detail.get("errors"), dict):
                body["errors"] = detail["errors"]
        else:
            message = str(detail) if detail else "Request failed."
            body = {
                "code": code,
                "message": message,
                "detail": message,
            }
        return JSONResponse(status_code=exc.status_code, content=body)

    @app.exception_handler(RequestValidationError)
    async def _handle_validation_error(
        _request: Request, exc: RequestValidationError
    ) -> JSONResponse:
        field_errors: dict[str, list[str]] = {}
        for err in exc.errors():
            loc = [str(part) for part in err.get("loc", ()) if part not in {"body", "query", "path"}]
            field = ".".join(loc) if loc else "non_field"
            msg = str(err.get("msg", "Invalid value."))
            field_errors.setdefault(field, []).append(msg)

        first_message = next(
            (msgs[0] for msgs in field_errors.values() if msgs),
            "Please review the submitted information and try again.",
        )
        return JSONResponse(
            status_code=status.HTTP_422_UNPROCESSABLE_CONTENT,
            content={
                "code": "validation_error",
                "message": first_message,
                "detail": first_message,
                "errors": field_errors,
            },
        )
