"""Persistence port decoupling Gemini OCR workflows from SQLite vs PostgreSQL."""

from __future__ import annotations

from datetime import datetime
from pathlib import Path
from typing import Any, Protocol

from .schemas import (
    GeminiDocumentExtractionPayload,
    OcrJobRecordResponse,
    OcrJobResponse,
)


class OcrPersistencePort(Protocol):
    """Abstract storage contract implemented by PostgresOcrRepository (primary backend)
    and SqliteOcrRepository (local automated tests).
    """

    def save_private_upload(self, job_id: str, file_bytes: bytes) -> Path: ...

    def purge_file(self, storage_path: str | None) -> bool: ...

    def get_existing_org_records(self, organization_id: str) -> list[dict[str, Any]]: ...

    def create_failed_job(
        self,
        *,
        job_id: str,
        organization_id: str,
        created_by: str,
        file_name: str,
        mime_type: str,
        size_bytes: int,
        model_used: str,
        consent_confirmed: bool,
        error_code: str,
        error_message: str,
    ) -> OcrJobResponse: ...

    def save_extraction_job(
        self,
        *,
        job_id: str,
        organization_id: str,
        created_by: str,
        file_name: str,
        mime_type: str,
        size_bytes: int,
        storage_path: Path,
        model_used: str,
        consent_confirmed: bool,
        payload: GeminiDocumentExtractionPayload,
    ) -> tuple[OcrJobResponse, list[OcrJobRecordResponse]]: ...

    def get_job(self, job_id: str) -> OcrJobResponse | None: ...

    def get_job_records(self, job_id: str) -> list[OcrJobRecordResponse]: ...

    def patch_record(
        self,
        *,
        job_id: str,
        record_id: str,
        organization_id: str,
        actor_id: str,
        field_updates: dict[str, Any],
        mark_verified: bool,
        exclude_from_import: bool,
        human_notes: str | None,
    ) -> OcrJobRecordResponse | None: ...

    def approve_job_transactionally(
        self,
        *,
        job_id: str,
        actor_id: str,
        duplicate_warnings_acknowledged: bool,
        selected_record_ids: list[str] | None = None,
        reviewer_notes: str | None = None,
    ) -> tuple[list[str], list[str], bool, datetime]: ...

    def cancel_job(
        self,
        *,
        job_id: str,
        actor_id: str,
    ) -> tuple[bool, datetime]: ...

    def purge_expired_documents(self, *, as_of: datetime | None = None) -> int: ...
