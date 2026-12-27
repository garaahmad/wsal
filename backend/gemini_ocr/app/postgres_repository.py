"""PostgreSQL repository adapter for the primary AccessBridge database.

IMPORTANT:
- Connects ONLY through the primary AccessBridge backend's existing PostgreSQL
  connection/pool factory (`connection_factory`).
- NEVER creates a second standalone production database and NEVER duplicates
  sensitive beneficiary records into an independent datastore.
- Reads existing beneficiary/aid records for duplicate checks via the injected
  `existing_records_loader` and writes human-approved imports via `record_importer`
  inside the SAME PostgreSQL transaction as updating `ocr_jobs` / `ocr_extracted_records`.
"""

from __future__ import annotations

import json
import os
import uuid
from contextlib import AbstractContextManager
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Callable

from .config import Settings
from .duplicate_detector import detect_duplicates_for_record
from .schemas import (
    DocumentType,
    DuplicateWarningSchema,
    ExtractedRecordFields,
    GeminiDocumentExtractionPayload,
    JobStatus,
    OcrJobRecordResponse,
    OcrJobResponse,
    RecordVerificationState,
)

ConnectionFactory = Callable[[], AbstractContextManager[Any]]
ExistingRecordsLoader = Callable[[Any, str], list[dict[str, Any]]]
ApprovedRecordImporter = Callable[..., str]


def _utc_now() -> datetime:
    return datetime.now(timezone.utc)


def _as_dict_or_list(value: Any) -> Any:
    if isinstance(value, (dict, list)):
        return value
    if isinstance(value, str):
        return json.loads(value)
    return value


def _as_datetime(value: Any) -> datetime:
    if isinstance(value, datetime):
        return value if value.tzinfo else value.replace(tzinfo=timezone.utc)
    return datetime.fromisoformat(str(value))


class PostgresOcrRepository:
    """Implements [OcrPersistencePort] on top of the primary AccessBridge PostgreSQL DB."""

    def __init__(
        self,
        *,
        settings: Settings,
        connection_factory: ConnectionFactory,
        existing_records_loader: ExistingRecordsLoader,
        record_importer: ApprovedRecordImporter,
    ) -> None:
        self._settings = settings
        self._connection_factory = connection_factory
        self._existing_records_loader = existing_records_loader
        self._record_importer = record_importer
        self._settings.private_storage_dir.mkdir(parents=True, exist_ok=True)
        try:
            os.chmod(self._settings.private_storage_dir, 0o700)
        except OSError:
            pass

    def save_private_upload(self, job_id: str, file_bytes: bytes) -> Path:
        path = self._settings.private_storage_dir / f"{job_id}.bin"
        path.write_bytes(file_bytes)
        try:
            os.chmod(path, 0o600)
        except OSError:
            pass
        return path

    def purge_file(self, storage_path: str | None) -> bool:
        if not storage_path:
            return True
        path = Path(storage_path)
        if path.exists():
            try:
                path.unlink()
            except OSError:
                return False
        return True

    def get_existing_org_records(self, organization_id: str) -> list[dict[str, Any]]:
        with self._connection_factory() as conn:
            cur = conn.cursor()
            return self._existing_records_loader(cur, organization_id)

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
    ) -> OcrJobResponse:
        now = _utc_now()
        expires_at = now + timedelta(hours=self._settings.retention_hours)
        with self._connection_factory() as conn:
            cur = conn.cursor()
            try:
                cur.execute(
                    """
                    INSERT INTO ocr_jobs (
                        job_id, organization_id, created_by, status, document_type,
                        file_name, mime_type, size_bytes, storage_path, model_used,
                        field_confidence_json, missing_fields_json, ambiguous_fields_json,
                        extraction_warnings_json, source_page, source_row,
                        consent_confirmed, retention_expires_at, document_purged,
                        error_code, error_message, created_at, updated_at
                    ) VALUES (
                        %s, %s, %s, %s, %s,
                        %s, %s, %s, %s, %s,
                        %s::jsonb, %s::jsonb, %s::jsonb,
                        %s::jsonb, %s, %s,
                        %s, %s, %s,
                        %s, %s, %s, %s
                    )
                    """,
                    (
                        job_id,
                        organization_id,
                        created_by,
                        JobStatus.FAILED.value,
                        DocumentType.UNKNOWN.value,
                        file_name,
                        mime_type,
                        size_bytes,
                        None,
                        model_used,
                        "{}",
                        "[]",
                        "[]",
                        "[]",
                        1,
                        None,
                        consent_confirmed,
                        expires_at,
                        True,
                        error_code,
                        error_message,
                        now,
                        now,
                    ),
                )
                conn.commit()
            except Exception:
                conn.rollback()
                raise
        job = self.get_job(job_id)
        assert job is not None
        return job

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
    ) -> tuple[OcrJobResponse, list[OcrJobRecordResponse]]:
        now = _utc_now()
        expires_at = now + timedelta(hours=self._settings.retention_hours)

        with self._connection_factory() as conn:
            cur = conn.cursor()
            try:
                existing_records = self._existing_records_loader(cur, organization_id)
                cur.execute(
                    """
                    INSERT INTO ocr_jobs (
                        job_id, organization_id, created_by, status, document_type,
                        file_name, mime_type, size_bytes, storage_path, model_used,
                        field_confidence_json, missing_fields_json, ambiguous_fields_json,
                        extraction_warnings_json, source_page, source_row,
                        consent_confirmed, retention_expires_at, document_purged,
                        error_code, error_message, created_at, updated_at
                    ) VALUES (
                        %s, %s, %s, %s, %s,
                        %s, %s, %s, %s, %s,
                        %s::jsonb, %s::jsonb, %s::jsonb,
                        %s::jsonb, %s, %s,
                        %s, %s, %s,
                        %s, %s, %s, %s
                    )
                    """,
                    (
                        job_id,
                        organization_id,
                        created_by,
                        JobStatus.PENDING_REVIEW.value,
                        payload.document_type.value,
                        file_name,
                        mime_type,
                        size_bytes,
                        str(storage_path),
                        model_used,
                        json.dumps(payload.field_confidence),
                        json.dumps(payload.missing_fields),
                        json.dumps(payload.ambiguous_fields),
                        json.dumps(payload.extraction_warnings, ensure_ascii=False),
                        payload.source_page,
                        payload.source_row,
                        consent_confirmed,
                        expires_at,
                        False,
                        None,
                        None,
                        now,
                        now,
                    ),
                )

                for extracted in payload.extracted_records:
                    record_id = f"rec-{uuid.uuid4().hex[:12]}"
                    warnings = detect_duplicates_for_record(
                        extracted.fields, existing_records
                    )
                    cur.execute(
                        """
                        INSERT INTO ocr_extracted_records (
                            record_id, job_id, organization_id, source_page, source_row,
                            fields_json, field_confidence_json, missing_fields_json,
                            ambiguous_fields_json, extraction_warnings_json,
                            verification_state, verified_fields_json,
                            duplicate_warnings_json, human_notes, updated_at
                        ) VALUES (
                            %s, %s, %s, %s, %s,
                            %s::jsonb, %s::jsonb, %s::jsonb,
                            %s::jsonb, %s::jsonb,
                            %s, %s::jsonb,
                            %s::jsonb, %s, %s
                        )
                        """,
                        (
                            record_id,
                            job_id,
                            organization_id,
                            extracted.source_page,
                            extracted.source_row,
                            extracted.fields.model_dump_json(),
                            json.dumps(extracted.field_confidence),
                            json.dumps(extracted.missing_fields),
                            json.dumps(extracted.ambiguous_fields),
                            json.dumps(
                                extracted.extraction_warnings, ensure_ascii=False
                            ),
                            RecordVerificationState.UNVERIFIED_MODEL_OUTPUT.value,
                            "[]",
                            json.dumps(
                                [w.model_dump() for w in warnings], ensure_ascii=False
                            ),
                            None,
                            now,
                        ),
                    )

                self._write_audit(
                    cur,
                    job_id=job_id,
                    organization_id=organization_id,
                    actor_id=created_by,
                    action="extracted_pending_review",
                    metadata={
                        "record_count": len(payload.extracted_records),
                        "document_type": payload.document_type.value,
                    },
                    created_at=now,
                )
                conn.commit()
            except Exception:
                conn.rollback()
                raise

        job = self.get_job(job_id)
        assert job is not None
        return job, self.get_job_records(job_id)

    def get_job(self, job_id: str) -> OcrJobResponse | None:
        with self._connection_factory() as conn:
            cur = conn.cursor()
            cur.execute("SELECT * FROM ocr_jobs WHERE job_id = %s", (job_id,))
            row = cur.fetchone()
            if row is None:
                return None
            job_dict = self._row_to_dict(cur, row)
            cur.execute(
                "SELECT duplicate_warnings_json FROM ocr_extracted_records WHERE job_id = %s",
                (job_id,),
            )
            rec_rows = cur.fetchall()
            dup_count = sum(
                len(_as_dict_or_list(self._row_to_dict(cur, r)["duplicate_warnings_json"]))
                for r in rec_rows
            )
            return self._dict_to_job(job_dict, len(rec_rows), dup_count)

    def get_job_records(self, job_id: str) -> list[OcrJobRecordResponse]:
        with self._connection_factory() as conn:
            cur = conn.cursor()
            cur.execute(
                """
                SELECT * FROM ocr_extracted_records
                WHERE job_id = %s
                ORDER BY source_page ASC, COALESCE(source_row, 0) ASC, record_id ASC
                """,
                (job_id,),
            )
            rows = cur.fetchall()
            return [self._dict_to_record(self._row_to_dict(cur, r)) for r in rows]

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
    ) -> OcrJobRecordResponse | None:
        now = _utc_now()
        with self._connection_factory() as conn:
            cur = conn.cursor()
            try:
                cur.execute(
                    """
                    SELECT * FROM ocr_extracted_records
                    WHERE job_id = %s AND record_id = %s
                    FOR UPDATE
                    """,
                    (job_id, record_id),
                )
                row = cur.fetchone()
                if row is None:
                    conn.rollback()
                    return None
                rec = self._row_to_dict(cur, row)
                current_fields = _as_dict_or_list(rec["fields_json"])
                merged = {**current_fields, **field_updates}
                validated_fields = ExtractedRecordFields.model_validate(merged)

                dumped = validated_fields.model_dump()
                missing_fields = [k for k, v in dumped.items() if v is None]
                ambiguous = [
                    k
                    for k in _as_dict_or_list(rec["ambiguous_fields_json"])
                    if k not in field_updates
                ]
                verified_fields: list[str] = list(
                    dict.fromkeys(
                        [
                            *_as_dict_or_list(rec["verified_fields_json"]),
                            *field_updates.keys(),
                        ]
                    )
                )

                if exclude_from_import:
                    state = RecordVerificationState.EXCLUDED
                elif mark_verified:
                    state = RecordVerificationState.HUMAN_VERIFIED
                    verified_fields = [k for k, v in dumped.items() if v is not None]
                else:
                    state = RecordVerificationState.HUMAN_EDITED_UNVERIFIED

                existing_records = self._existing_records_loader(cur, organization_id)
                warnings = detect_duplicates_for_record(
                    validated_fields, existing_records
                )

                cur.execute(
                    """
                    UPDATE ocr_extracted_records
                    SET fields_json = %s::jsonb,
                        missing_fields_json = %s::jsonb,
                        ambiguous_fields_json = %s::jsonb,
                        verification_state = %s,
                        verified_fields_json = %s::jsonb,
                        duplicate_warnings_json = %s::jsonb,
                        human_notes = COALESCE(%s, human_notes),
                        updated_at = %s
                    WHERE job_id = %s AND record_id = %s
                    """,
                    (
                        validated_fields.model_dump_json(),
                        json.dumps(missing_fields),
                        json.dumps(ambiguous),
                        state.value,
                        json.dumps(verified_fields),
                        json.dumps(
                            [w.model_dump() for w in warnings], ensure_ascii=False
                        ),
                        human_notes,
                        now,
                        job_id,
                        record_id,
                    ),
                )
                cur.execute(
                    "UPDATE ocr_jobs SET updated_at = %s WHERE job_id = %s",
                    (now, job_id),
                )
                self._write_audit(
                    cur,
                    job_id=job_id,
                    organization_id=organization_id,
                    actor_id=actor_id,
                    action="record_edited",
                    metadata={
                        "record_id": record_id,
                        "verification_state": state.value,
                        "duplicate_count": len(warnings),
                    },
                    created_at=now,
                )
                conn.commit()
            except Exception:
                conn.rollback()
                raise

        records = [r for r in self.get_job_records(job_id) if r.record_id == record_id]
        return records[0] if records else None

    def approve_job_transactionally(
        self,
        *,
        job_id: str,
        actor_id: str,
        duplicate_warnings_acknowledged: bool,
        selected_record_ids: list[str] | None = None,
        reviewer_notes: str | None = None,
    ) -> tuple[list[str], list[str], bool, datetime]:
        now = _utc_now()
        with self._connection_factory() as conn:
            cur = conn.cursor()
            try:
                cur.execute(
                    "SELECT * FROM ocr_jobs WHERE job_id = %s FOR UPDATE",
                    (job_id,),
                )
                row = cur.fetchone()
                if row is None:
                    raise KeyError("OCR job not found.")
                job = self._row_to_dict(cur, row)

                status = JobStatus(job["status"])
                if status != JobStatus.PENDING_REVIEW:
                    raise ValueError(
                        f"Job cannot be approved from status '{status.value}'."
                    )

                cur.execute(
                    """
                    SELECT * FROM ocr_extracted_records
                    WHERE job_id = %s
                    ORDER BY source_page ASC, COALESCE(source_row, 0) ASC, record_id ASC
                    FOR UPDATE
                    """,
                    (job_id,),
                )
                record_dicts = [self._row_to_dict(cur, r) for r in cur.fetchall()]

                selected_set = (
                    set(selected_record_ids) if selected_record_ids is not None else None
                )
                to_import: list[dict[str, Any]] = []
                skipped_ids: list[str] = []

                for rec in record_dicts:
                    rec_id = rec["record_id"]
                    state = RecordVerificationState(rec["verification_state"])
                    if state == RecordVerificationState.EXCLUDED:
                        skipped_ids.append(rec_id)
                        continue
                    if selected_set is not None and rec_id not in selected_set:
                        skipped_ids.append(rec_id)
                        continue
                    to_import.append(rec)

                if not to_import:
                    raise ValueError("No eligible extracted records selected for import.")

                has_duplicates = any(
                    len(_as_dict_or_list(r["duplicate_warnings_json"])) > 0
                    for r in to_import
                )
                if has_duplicates and not duplicate_warnings_acknowledged:
                    raise PermissionError(
                        "Duplicate warnings detected on selected records. "
                        "Explicitly acknowledge duplicate warnings before approving import "
                        "(records are never auto-merged)."
                    )

                imported_ids: list[str] = []
                for rec in to_import:
                    fields = ExtractedRecordFields.model_validate(
                        _as_dict_or_list(rec["fields_json"])
                    )
                    if not fields.full_name and not fields.beneficiary_reference:
                        raise ValueError(
                            f"Record {rec['record_id']} must contain at least full_name or "
                            "beneficiary_reference before import."
                        )

                    # Delegate write to the primary AccessBridge database tables
                    # inside this SAME PostgreSQL transaction (zero auto-merge).
                    target_id = self._record_importer(
                        cur,
                        organization_id=job["organization_id"],
                        actor_id=actor_id,
                        document_type=DocumentType(job["document_type"]),
                        fields=fields,
                        job_id=job_id,
                        source_record_id=rec["record_id"],
                    )
                    cur.execute(
                        """
                        UPDATE ocr_extracted_records
                        SET verification_state = %s,
                            imported_target_id = %s,
                            updated_at = %s
                        WHERE record_id = %s
                        """,
                        (
                            RecordVerificationState.IMPORTED.value,
                            target_id,
                            now,
                            rec["record_id"],
                        ),
                    )
                    imported_ids.append(target_id)

                purged = self.purge_file(job.get("storage_path"))
                cur.execute(
                    """
                    UPDATE ocr_jobs
                    SET status = %s,
                        document_purged = %s,
                        storage_path = NULL,
                        updated_at = %s
                    WHERE job_id = %s
                    """,
                    (JobStatus.APPROVED.value, purged, now, job_id),
                )
                self._write_audit(
                    cur,
                    job_id=job_id,
                    organization_id=job["organization_id"],
                    actor_id=actor_id,
                    action="approved_and_imported",
                    metadata={
                        "imported_count": len(imported_ids),
                        "skipped_count": len(skipped_ids),
                        "duplicate_acknowledged": duplicate_warnings_acknowledged,
                        "has_notes": bool(reviewer_notes),
                    },
                    created_at=now,
                )
                conn.commit()
                return imported_ids, skipped_ids, purged, now
            except Exception:
                conn.rollback()
                raise

    def cancel_job(self, *, job_id: str, actor_id: str) -> tuple[bool, datetime]:
        now = _utc_now()
        with self._connection_factory() as conn:
            cur = conn.cursor()
            try:
                cur.execute(
                    "SELECT * FROM ocr_jobs WHERE job_id = %s FOR UPDATE",
                    (job_id,),
                )
                row = cur.fetchone()
                if row is None:
                    raise KeyError("OCR job not found.")
                job = self._row_to_dict(cur, row)
                if JobStatus(job["status"]) == JobStatus.APPROVED:
                    raise ValueError("Cannot cancel an already approved OCR job.")

                purged = self.purge_file(job.get("storage_path"))
                cur.execute(
                    """
                    UPDATE ocr_jobs
                    SET status = %s,
                        document_purged = %s,
                        storage_path = NULL,
                        updated_at = %s
                    WHERE job_id = %s
                    """,
                    (JobStatus.CANCELLED.value, purged, now, job_id),
                )
                self._write_audit(
                    cur,
                    job_id=job_id,
                    organization_id=job["organization_id"],
                    actor_id=actor_id,
                    action="cancelled_and_purged",
                    metadata={"document_purged": purged},
                    created_at=now,
                )
                conn.commit()
                return purged, now
            except Exception:
                conn.rollback()
                raise

    def purge_expired_documents(self, *, as_of: datetime | None = None) -> int:
        cutoff = as_of or _utc_now()
        purged_count = 0
        with self._connection_factory() as conn:
            cur = conn.cursor()
            try:
                cur.execute(
                    """
                    SELECT job_id, storage_path FROM ocr_jobs
                    WHERE document_purged = FALSE AND retention_expires_at <= %s
                    FOR UPDATE
                    """,
                    (cutoff,),
                )
                rows = [self._row_to_dict(cur, r) for r in cur.fetchall()]
                for row in rows:
                    if self.purge_file(row.get("storage_path")):
                        cur.execute(
                            """
                            UPDATE ocr_jobs
                            SET document_purged = TRUE, storage_path = NULL, updated_at = %s
                            WHERE job_id = %s
                            """,
                            (_utc_now(), row["job_id"]),
                        )
                        purged_count += 1
                conn.commit()
            except Exception:
                conn.rollback()
                raise
        return purged_count

    @staticmethod
    def _write_audit(
        cur: Any,
        *,
        job_id: str,
        organization_id: str,
        actor_id: str,
        action: str,
        metadata: dict[str, Any],
        created_at: datetime,
    ) -> None:
        cur.execute(
            """
            INSERT INTO ocr_audit_events (
                event_id, job_id, organization_id, actor_id, action, metadata_json, created_at
            ) VALUES (%s, %s, %s, %s, %s, %s::jsonb, %s)
            """,
            (
                f"aud-{uuid.uuid4().hex[:12]}",
                job_id,
                organization_id,
                actor_id,
                action,
                json.dumps(metadata, ensure_ascii=True),
                created_at,
            ),
        )

    @staticmethod
    def _row_to_dict(cur: Any, row: Any) -> dict[str, Any]:
        if isinstance(row, dict):
            return row
        columns = [desc[0] for desc in cur.description]
        return dict(zip(columns, row))

    @staticmethod
    def _dict_to_job(
        row: dict[str, Any],
        record_count: int,
        duplicate_count: int,
    ) -> OcrJobResponse:
        return OcrJobResponse(
            job_id=row["job_id"],
            organization_id=row["organization_id"],
            status=JobStatus(row["status"]),
            document_type=DocumentType(row["document_type"]),
            file_name=row["file_name"],
            mime_type=row["mime_type"],
            size_bytes=int(row["size_bytes"]),
            model_used=row["model_used"],
            extracted_record_count=record_count,
            duplicate_warning_count=duplicate_count,
            field_confidence=_as_dict_or_list(row["field_confidence_json"]),
            missing_fields=_as_dict_or_list(row["missing_fields_json"]),
            ambiguous_fields=_as_dict_or_list(row["ambiguous_fields_json"]),
            extraction_warnings=_as_dict_or_list(row["extraction_warnings_json"]),
            source_page=int(row["source_page"]),
            source_row=row.get("source_row"),
            consent_confirmed=bool(row["consent_confirmed"]),
            retention_expires_at=_as_datetime(row["retention_expires_at"]),
            document_purged=bool(row["document_purged"]),
            error_code=row.get("error_code"),
            error_message=row.get("error_message"),
            created_at=_as_datetime(row["created_at"]),
            updated_at=_as_datetime(row["updated_at"]),
        )

    @staticmethod
    def _dict_to_record(row: dict[str, Any]) -> OcrJobRecordResponse:
        warnings = [
            DuplicateWarningSchema.model_validate(item)
            for item in _as_dict_or_list(row["duplicate_warnings_json"])
        ]
        return OcrJobRecordResponse(
            record_id=row["record_id"],
            job_id=row["job_id"],
            source_page=int(row["source_page"]),
            source_row=row.get("source_row"),
            fields=ExtractedRecordFields.model_validate(
                _as_dict_or_list(row["fields_json"])
            ),
            field_confidence=_as_dict_or_list(row["field_confidence_json"]),
            missing_fields=_as_dict_or_list(row["missing_fields_json"]),
            ambiguous_fields=_as_dict_or_list(row["ambiguous_fields_json"]),
            extraction_warnings=_as_dict_or_list(row["extraction_warnings_json"]),
            verification_state=RecordVerificationState(row["verification_state"]),
            verified_fields=_as_dict_or_list(row["verified_fields_json"]),
            duplicate_warnings=warnings,
            human_notes=row.get("human_notes"),
            updated_at=_as_datetime(row["updated_at"]),
        )
