"""Transactional SQLite store, private file vault, and retention enforcement."""

from __future__ import annotations

import json
import os
import sqlite3
import uuid
from contextlib import contextmanager
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Iterator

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


def utc_now() -> datetime:
    return datetime.now(timezone.utc)


def validate_file_magic_bytes(file_bytes: bytes, mime_type: str) -> bool:
    """Validates actual binary file headers so spoofed/corrupted uploads are rejected."""
    if not file_bytes:
        return False
    normalized = mime_type.lower().strip()
    if normalized == "application/pdf":
        return file_bytes[:5] == b"%PDF-"
    if normalized in {"image/jpeg", "image/jpg"}:
        return file_bytes[:3] == b"\xff\xd8\xff"
    if normalized == "image/png":
        return file_bytes[:8] == b"\x89PNG\r\n\x1a\n"
    if normalized == "image/webp":
        return len(file_bytes) >= 12 and file_bytes[:4] == b"RIFF" and file_bytes[8:12] == b"WEBP"
    if normalized in {"image/heic", "image/heif"}:
        return len(file_bytes) >= 12 and file_bytes[4:8] == b"ftyp"
    return False


class OcrStorageRepository:
    """SQLite persistence for OCR jobs, extracted review records, and transactional imports."""

    def __init__(self, settings: Settings) -> None:
        self._settings = settings
        self._settings.database_path.parent.mkdir(parents=True, exist_ok=True)
        self._settings.private_storage_dir.mkdir(parents=True, exist_ok=True)
        try:
            os.chmod(self._settings.private_storage_dir, 0o700)
        except OSError:
            pass
        self._init_schema()

    @contextmanager
    def _connect(self) -> Iterator[sqlite3.Connection]:
        conn = sqlite3.connect(str(self._settings.database_path), isolation_level=None)
        conn.row_factory = sqlite3.Row
        conn.execute("PRAGMA foreign_keys = ON")
        try:
            yield conn
        finally:
            conn.close()

    def _init_schema(self) -> None:
        with self._connect() as conn:
            conn.executescript(
                """
                CREATE TABLE IF NOT EXISTS ocr_jobs (
                    job_id TEXT PRIMARY KEY,
                    organization_id TEXT NOT NULL,
                    created_by TEXT NOT NULL,
                    status TEXT NOT NULL,
                    document_type TEXT NOT NULL,
                    file_name TEXT NOT NULL,
                    mime_type TEXT NOT NULL,
                    size_bytes INTEGER NOT NULL,
                    storage_path TEXT,
                    model_used TEXT NOT NULL,
                    field_confidence_json TEXT NOT NULL,
                    missing_fields_json TEXT NOT NULL,
                    ambiguous_fields_json TEXT NOT NULL,
                    extraction_warnings_json TEXT NOT NULL,
                    source_page INTEGER NOT NULL DEFAULT 1,
                    source_row INTEGER,
                    consent_confirmed INTEGER NOT NULL,
                    retention_expires_at TEXT NOT NULL,
                    document_purged INTEGER NOT NULL DEFAULT 0,
                    error_code TEXT,
                    error_message TEXT,
                    created_at TEXT NOT NULL,
                    updated_at TEXT NOT NULL
                );

                CREATE TABLE IF NOT EXISTS ocr_extracted_records (
                    record_id TEXT PRIMARY KEY,
                    job_id TEXT NOT NULL,
                    organization_id TEXT NOT NULL,
                    source_page INTEGER NOT NULL,
                    source_row INTEGER,
                    fields_json TEXT NOT NULL,
                    field_confidence_json TEXT NOT NULL,
                    missing_fields_json TEXT NOT NULL,
                    ambiguous_fields_json TEXT NOT NULL,
                    extraction_warnings_json TEXT NOT NULL,
                    verification_state TEXT NOT NULL,
                    verified_fields_json TEXT NOT NULL,
                    duplicate_warnings_json TEXT NOT NULL,
                    human_notes TEXT,
                    imported_target_id TEXT,
                    updated_at TEXT NOT NULL,
                    FOREIGN KEY (job_id) REFERENCES ocr_jobs(job_id) ON DELETE CASCADE
                );

                CREATE TABLE IF NOT EXISTS accessbridge_records (
                    id TEXT PRIMARY KEY,
                    organization_id TEXT NOT NULL,
                    source_job_id TEXT,
                    source_record_id TEXT,
                    document_type TEXT NOT NULL,
                    full_name TEXT,
                    beneficiary_reference TEXT,
                    family_size INTEGER,
                    shelter TEXT,
                    phone_number TEXT,
                    need_category TEXT,
                    aid_category TEXT,
                    aid_delivery_date TEXT,
                    organization_name TEXT,
                    record_status TEXT,
                    created_by TEXT NOT NULL,
                    created_at TEXT NOT NULL
                );

                CREATE INDEX IF NOT EXISTS idx_ab_records_org
                ON accessbridge_records (organization_id);

                CREATE TABLE IF NOT EXISTS ocr_audit_events (
                    event_id TEXT PRIMARY KEY,
                    job_id TEXT NOT NULL,
                    organization_id TEXT NOT NULL,
                    actor_id TEXT NOT NULL,
                    action TEXT NOT NULL,
                    metadata_json TEXT NOT NULL,
                    created_at TEXT NOT NULL
                );
                """
            )

    def save_private_upload(self, job_id: str, file_bytes: bytes) -> Path:
        """Writes upload to non-public storage with restrictive permissions."""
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

    def seed_existing_record(
        self,
        *,
        organization_id: str,
        full_name: str | None = None,
        beneficiary_reference: str | None = None,
        family_size: int | None = None,
        shelter: str | None = None,
        phone_number: str | None = None,
        need_category: str | None = None,
        aid_category: str | None = None,
        aid_delivery_date: str | None = None,
        organization_name: str | None = None,
        record_status: str | None = "active",
        created_by: str = "system",
    ) -> str:
        """Inserts an existing AccessBridge record (used by integration & duplicate tests)."""
        rec_id = f"ab-{uuid.uuid4().hex[:12]}"
        now = utc_now().isoformat()
        with self._connect() as conn:
            conn.execute(
                """
                INSERT INTO accessbridge_records (
                    id, organization_id, document_type, full_name, beneficiary_reference,
                    family_size, shelter, phone_number, need_category, aid_category,
                    aid_delivery_date, organization_name, record_status, created_by, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    rec_id,
                    organization_id,
                    DocumentType.FAMILY_REGISTRATION_LIST.value,
                    full_name,
                    beneficiary_reference,
                    family_size,
                    shelter,
                    phone_number,
                    need_category,
                    aid_category,
                    aid_delivery_date,
                    organization_name,
                    record_status,
                    created_by,
                    now,
                ),
            )
        return rec_id

    def get_existing_org_records(self, organization_id: str) -> list[dict[str, Any]]:
        with self._connect() as conn:
            rows = conn.execute(
                "SELECT * FROM accessbridge_records WHERE organization_id = ?",
                (organization_id,),
            ).fetchall()
            return [dict(row) for row in rows]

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
        now = utc_now()
        expires_at = now + timedelta(hours=self._settings.retention_hours)
        with self._connect() as conn:
            conn.execute("BEGIN IMMEDIATE")
            try:
                conn.execute(
                    """
                    INSERT INTO ocr_jobs (
                        job_id, organization_id, created_by, status, document_type,
                        file_name, mime_type, size_bytes, storage_path, model_used,
                        field_confidence_json, missing_fields_json, ambiguous_fields_json,
                        extraction_warnings_json, source_page, source_row,
                        consent_confirmed, retention_expires_at, document_purged,
                        error_code, error_message, created_at, updated_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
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
                        1 if consent_confirmed else 0,
                        expires_at.isoformat(),
                        1,
                        error_code,
                        error_message,
                        now.isoformat(),
                        now.isoformat(),
                    ),
                )
                conn.execute("COMMIT")
            except Exception:
                conn.execute("ROLLBACK")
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
        now = utc_now()
        expires_at = now + timedelta(hours=self._settings.retention_hours)
        existing_records = self.get_existing_org_records(organization_id)

        with self._connect() as conn:
            conn.execute("BEGIN IMMEDIATE")
            try:
                conn.execute(
                    """
                    INSERT INTO ocr_jobs (
                        job_id, organization_id, created_by, status, document_type,
                        file_name, mime_type, size_bytes, storage_path, model_used,
                        field_confidence_json, missing_fields_json, ambiguous_fields_json,
                        extraction_warnings_json, source_page, source_row,
                        consent_confirmed, retention_expires_at, document_purged,
                        error_code, error_message, created_at, updated_at
                    ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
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
                        1 if consent_confirmed else 0,
                        expires_at.isoformat(),
                        0,
                        None,
                        None,
                        now.isoformat(),
                        now.isoformat(),
                    ),
                )

                for extracted in payload.extracted_records:
                    record_id = f"rec-{uuid.uuid4().hex[:12]}"
                    warnings = detect_duplicates_for_record(
                        extracted.fields, existing_records
                    )
                    conn.execute(
                        """
                        INSERT INTO ocr_extracted_records (
                            record_id, job_id, organization_id, source_page, source_row,
                            fields_json, field_confidence_json, missing_fields_json,
                            ambiguous_fields_json, extraction_warnings_json,
                            verification_state, verified_fields_json,
                            duplicate_warnings_json, human_notes, updated_at
                        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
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
                            now.isoformat(),
                        ),
                    )

                self._write_audit(
                    conn,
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
                conn.execute("COMMIT")
            except Exception:
                conn.execute("ROLLBACK")
                raise

        job = self.get_job(job_id)
        assert job is not None
        records = self.get_job_records(job_id)
        return job, records

    def get_job(self, job_id: str) -> OcrJobResponse | None:
        with self._connect() as conn:
            row = conn.execute(
                "SELECT * FROM ocr_jobs WHERE job_id = ?", (job_id,)
            ).fetchone()
            if row is None:
                return None
            rec_rows = conn.execute(
                "SELECT duplicate_warnings_json FROM ocr_extracted_records WHERE job_id = ?",
                (job_id,),
            ).fetchall()
            dup_count = sum(
                len(json.loads(r["duplicate_warnings_json"])) for r in rec_rows
            )
            return self._row_to_job(row, len(rec_rows), dup_count)

    def get_job_records(self, job_id: str) -> list[OcrJobRecordResponse]:
        with self._connect() as conn:
            rows = conn.execute(
                """
                SELECT * FROM ocr_extracted_records
                WHERE job_id = ?
                ORDER BY source_page ASC, COALESCE(source_row, 0) ASC, rowid ASC
                """,
                (job_id,),
            ).fetchall()
            return [self._row_to_record(row) for row in rows]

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
        now = utc_now()
        existing_org_records = self.get_existing_org_records(organization_id)

        with self._connect() as conn:
            conn.execute("BEGIN IMMEDIATE")
            try:
                row = conn.execute(
                    """
                    SELECT * FROM ocr_extracted_records
                    WHERE job_id = ? AND record_id = ?
                    """,
                    (job_id, record_id),
                ).fetchone()
                if row is None:
                    conn.execute("ROLLBACK")
                    return None

                current_fields = json.loads(row["fields_json"])
                merged = {**current_fields, **field_updates}
                validated_fields = ExtractedRecordFields.model_validate(merged)

                # Recompute missing_fields and clear resolved ambiguous_fields
                dumped = validated_fields.model_dump()
                missing_fields = [k for k, v in dumped.items() if v is None]
                ambiguous = [
                    k
                    for k in json.loads(row["ambiguous_fields_json"])
                    if k not in field_updates
                ]

                verified_fields: list[str] = list(
                    dict.fromkeys(
                        [
                            *json.loads(row["verified_fields_json"]),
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

                # Re-run duplicate detection against existing AccessBridge records
                warnings = detect_duplicates_for_record(
                    validated_fields, existing_org_records
                )

                conn.execute(
                    """
                    UPDATE ocr_extracted_records
                    SET fields_json = ?,
                        missing_fields_json = ?,
                        ambiguous_fields_json = ?,
                        verification_state = ?,
                        verified_fields_json = ?,
                        duplicate_warnings_json = ?,
                        human_notes = COALESCE(?, human_notes),
                        updated_at = ?
                    WHERE job_id = ? AND record_id = ?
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
                        now.isoformat(),
                        job_id,
                        record_id,
                    ),
                )
                conn.execute(
                    "UPDATE ocr_jobs SET updated_at = ? WHERE job_id = ?",
                    (now.isoformat(), job_id),
                )
                self._write_audit(
                    conn,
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
                conn.execute("COMMIT")
            except Exception:
                conn.execute("ROLLBACK")
                raise

        with self._connect() as conn:
            updated = conn.execute(
                "SELECT * FROM ocr_extracted_records WHERE job_id = ? AND record_id = ?",
                (job_id, record_id),
            ).fetchone()
            return self._row_to_record(updated) if updated else None

    def approve_job_transactionally(
        self,
        *,
        job_id: str,
        actor_id: str,
        duplicate_warnings_acknowledged: bool,
        selected_record_ids: list[str] | None = None,
        reviewer_notes: str | None = None,
    ) -> tuple[list[str], list[str], bool, datetime]:
        """Imports human-approved extracted records atomically without auto-merging."""
        now = utc_now()
        storage_path_to_purge: str | None = None

        with self._connect() as conn:
            conn.execute("BEGIN IMMEDIATE")
            try:
                job_row = conn.execute(
                    "SELECT * FROM ocr_jobs WHERE job_id = ?", (job_id,)
                ).fetchone()
                if job_row is None:
                    raise KeyError("OCR job not found.")

                status = JobStatus(job_row["status"])
                if status != JobStatus.PENDING_REVIEW:
                    raise ValueError(
                        f"Job cannot be approved from status '{status.value}'."
                    )

                storage_path_to_purge = job_row["storage_path"]
                record_rows = conn.execute(
                    """
                    SELECT * FROM ocr_extracted_records
                    WHERE job_id = ?
                    ORDER BY source_page ASC, COALESCE(source_row, 0) ASC, rowid ASC
                    """,
                    (job_id,),
                ).fetchall()

                selected_set = (
                    set(selected_record_ids) if selected_record_ids is not None else None
                )
                to_import: list[sqlite3.Row] = []
                skipped_ids: list[str] = []

                for row in record_rows:
                    rec_id = row["record_id"]
                    state = RecordVerificationState(row["verification_state"])
                    if state == RecordVerificationState.EXCLUDED:
                        skipped_ids.append(rec_id)
                        continue
                    if selected_set is not None and rec_id not in selected_set:
                        skipped_ids.append(rec_id)
                        continue
                    to_import.append(row)

                if not to_import:
                    raise ValueError("No eligible extracted records selected for import.")

                # Enforce duplicate acknowledgement before transactional import
                has_duplicates = any(
                    len(json.loads(r["duplicate_warnings_json"])) > 0 for r in to_import
                )
                if has_duplicates and not duplicate_warnings_acknowledged:
                    raise PermissionError(
                        "Duplicate warnings detected on selected records. "
                        "Explicitly acknowledge duplicate warnings before approving import "
                        "(records are never auto-merged)."
                    )

                imported_ids: list[str] = []
                for row in to_import:
                    fields = ExtractedRecordFields.model_validate_json(row["fields_json"])
                    if not fields.full_name and not fields.beneficiary_reference:
                        raise ValueError(
                            f"Record {row['record_id']} must contain at least full_name or "
                            "beneficiary_reference before import."
                        )

                    new_record_id = f"ab-{uuid.uuid4().hex[:12]}"
                    conn.execute(
                        """
                        INSERT INTO accessbridge_records (
                            id, organization_id, source_job_id, source_record_id,
                            document_type, full_name, beneficiary_reference, family_size,
                            shelter, phone_number, need_category, aid_category,
                            aid_delivery_date, organization_name, record_status,
                            created_by, created_at
                        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                        """,
                        (
                            new_record_id,
                            job_row["organization_id"],
                            job_id,
                            row["record_id"],
                            job_row["document_type"],
                            fields.full_name,
                            fields.beneficiary_reference,
                            fields.family_size,
                            fields.shelter,
                            fields.phone_number,
                            fields.need_category,
                            fields.aid_category,
                            fields.aid_delivery_date,
                            fields.organization_name,
                            fields.record_status or "active",
                            actor_id,
                            now.isoformat(),
                        ),
                    )
                    conn.execute(
                        """
                        UPDATE ocr_extracted_records
                        SET verification_state = ?,
                            imported_target_id = ?,
                            updated_at = ?
                        WHERE record_id = ?
                        """,
                        (
                            RecordVerificationState.IMPORTED.value,
                            new_record_id,
                            now.isoformat(),
                            row["record_id"],
                        ),
                    )
                    imported_ids.append(new_record_id)

                purged = self.purge_file(storage_path_to_purge)
                conn.execute(
                    """
                    UPDATE ocr_jobs
                    SET status = ?,
                        document_purged = ?,
                        storage_path = NULL,
                        updated_at = ?
                    WHERE job_id = ?
                    """,
                    (
                        JobStatus.APPROVED.value,
                        1 if purged else 0,
                        now.isoformat(),
                        job_id,
                    ),
                )
                self._write_audit(
                    conn,
                    job_id=job_id,
                    organization_id=job_row["organization_id"],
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
                conn.execute("COMMIT")
                return imported_ids, skipped_ids, purged, now
            except Exception:
                conn.execute("ROLLBACK")
                raise

    def cancel_job(self, *, job_id: str, actor_id: str) -> tuple[bool, datetime]:
        now = utc_now()
        with self._connect() as conn:
            conn.execute("BEGIN IMMEDIATE")
            try:
                job_row = conn.execute(
                    "SELECT * FROM ocr_jobs WHERE job_id = ?", (job_id,)
                ).fetchone()
                if job_row is None:
                    raise KeyError("OCR job not found.")

                status = JobStatus(job_row["status"])
                if status == JobStatus.APPROVED:
                    raise ValueError("Cannot cancel an already approved OCR job.")

                purged = self.purge_file(job_row["storage_path"])
                conn.execute(
                    """
                    UPDATE ocr_jobs
                    SET status = ?,
                        document_purged = ?,
                        storage_path = NULL,
                        updated_at = ?
                    WHERE job_id = ?
                    """,
                    (
                        JobStatus.CANCELLED.value,
                        1 if purged else 0,
                        now.isoformat(),
                        job_id,
                    ),
                )
                self._write_audit(
                    conn,
                    job_id=job_id,
                    organization_id=job_row["organization_id"],
                    actor_id=actor_id,
                    action="cancelled_and_purged",
                    metadata={"document_purged": purged},
                    created_at=now,
                )
                conn.execute("COMMIT")
                return purged, now
            except Exception:
                conn.execute("ROLLBACK")
                raise

    def purge_expired_documents(self, *, as_of: datetime | None = None) -> int:
        """Deletes uploaded document binaries past their retention deadline."""
        cutoff = (as_of or utc_now()).isoformat()
        purged_count = 0
        with self._connect() as conn:
            conn.execute("BEGIN IMMEDIATE")
            try:
                rows = conn.execute(
                    """
                    SELECT job_id, storage_path FROM ocr_jobs
                    WHERE document_purged = 0 AND retention_expires_at <= ?
                    """,
                    (cutoff,),
                ).fetchall()
                for row in rows:
                    if self.purge_file(row["storage_path"]):
                        conn.execute(
                            """
                            UPDATE ocr_jobs
                            SET document_purged = 1, storage_path = NULL, updated_at = ?
                            WHERE job_id = ?
                            """,
                            (utc_now().isoformat(), row["job_id"]),
                        )
                        purged_count += 1
                conn.execute("COMMIT")
            except Exception:
                conn.execute("ROLLBACK")
                raise
        return purged_count

    def _write_audit(
        self,
        conn: sqlite3.Connection,
        *,
        job_id: str,
        organization_id: str,
        actor_id: str,
        action: str,
        metadata: dict[str, Any],
        created_at: datetime,
    ) -> None:
        conn.execute(
            """
            INSERT INTO ocr_audit_events (
                event_id, job_id, organization_id, actor_id, action, metadata_json, created_at
            ) VALUES (?, ?, ?, ?, ?, ?, ?)
            """,
            (
                f"aud-{uuid.uuid4().hex[:12]}",
                job_id,
                organization_id,
                actor_id,
                action,
                json.dumps(metadata, ensure_ascii=True),
                created_at.isoformat(),
            ),
        )

    @staticmethod
    def _row_to_job(
        row: sqlite3.Row,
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
            size_bytes=row["size_bytes"],
            model_used=row["model_used"],
            extracted_record_count=record_count,
            duplicate_warning_count=duplicate_count,
            field_confidence=json.loads(row["field_confidence_json"]),
            missing_fields=json.loads(row["missing_fields_json"]),
            ambiguous_fields=json.loads(row["ambiguous_fields_json"]),
            extraction_warnings=json.loads(row["extraction_warnings_json"]),
            source_page=row["source_page"],
            source_row=row["source_row"],
            consent_confirmed=bool(row["consent_confirmed"]),
            retention_expires_at=datetime.fromisoformat(row["retention_expires_at"]),
            document_purged=bool(row["document_purged"]),
            error_code=row["error_code"],
            error_message=row["error_message"],
            created_at=datetime.fromisoformat(row["created_at"]),
            updated_at=datetime.fromisoformat(row["updated_at"]),
        )

    @staticmethod
    def _row_to_record(row: sqlite3.Row) -> OcrJobRecordResponse:
        warnings = [
            DuplicateWarningSchema.model_validate(item)
            for item in json.loads(row["duplicate_warnings_json"])
        ]
        return OcrJobRecordResponse(
            record_id=row["record_id"],
            job_id=row["job_id"],
            source_page=row["source_page"],
            source_row=row["source_row"],
            fields=ExtractedRecordFields.model_validate_json(row["fields_json"]),
            field_confidence=json.loads(row["field_confidence_json"]),
            missing_fields=json.loads(row["missing_fields_json"]),
            ambiguous_fields=json.loads(row["ambiguous_fields_json"]),
            extraction_warnings=json.loads(row["extraction_warnings_json"]),
            verification_state=RecordVerificationState(row["verification_state"]),
            verified_fields=json.loads(row["verified_fields_json"]),
            duplicate_warnings=warnings,
            human_notes=row["human_notes"],
            updated_at=datetime.fromisoformat(row["updated_at"]),
        )
