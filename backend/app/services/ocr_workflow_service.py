"""PostgreSQL-backed transactional OCR workflow, private vault, and human-approved import."""

from __future__ import annotations

import os
import uuid
from datetime import date, datetime, timedelta
from pathlib import Path
from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from ..core.audit import write_audit_log
from ..core.config import Settings
from ..core.security import generate_reference_code, utc_now
from ..models.beneficiary import Beneficiary, ConsentRecord, Family
from ..models.enums import (
    ConsentPurpose,
    DocumentType,
    OcrJobStatus,
    RecordVerificationState,
)
from ..models.ocr import OcrExtractedRecord, OcrJob
from ..models.operations import AidRecord
from ..models.organization import Shelter
from ..schemas.ocr import (
    ExtractedRecordFields,
    GeminiDocumentExtractionPayload,
    OcrDuplicateWarningSchema,
    OcrJobRecordResponse,
    OcrJobResponse,
)
from .duplicate_service import (
    detect_duplicates_for_record,
    load_org_comparison_records,
    normalize_name_for_matching,
)


def validate_file_magic_bytes(file_bytes: bytes, mime_type: str) -> bool:
    """Validates actual binary headers so spoofed or corrupted uploads are rejected."""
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
        return (
            len(file_bytes) >= 12
            and file_bytes[:4] == b"RIFF"
            and file_bytes[8:12] == b"WEBP"
        )
    if normalized in {"image/heic", "image/heif"}:
        return len(file_bytes) >= 12 and file_bytes[4:8] == b"ftyp"
    return False


class OcrWorkflowService:
    """Coordinates private binary staging, DB persistence, edits, approval, and purge."""

    def __init__(self, settings: Settings) -> None:
        self._settings = settings
        self._settings.ocr_storage_dir.mkdir(parents=True, exist_ok=True)
        try:
            os.chmod(self._settings.ocr_storage_dir, 0o700)
        except OSError:
            pass

    def save_private_upload(self, job_id: str, file_bytes: bytes) -> Path:
        self._settings.ocr_storage_dir.mkdir(parents=True, exist_ok=True)
        path = self._settings.ocr_storage_dir / f"{job_id}.bin"
        path.write_bytes(file_bytes)
        try:
            os.chmod(path, 0o600)
        except OSError:
            pass
        return path

    @staticmethod
    def purge_file(storage_path: str | None) -> bool:
        if not storage_path:
            return True
        path = Path(storage_path)
        if path.exists():
            try:
                path.unlink()
            except OSError:
                return False
        return True

    def create_failed_job(
        self,
        db: Session,
        *,
        job_id: str,
        organization_id: str,
        actor_user_id: str,
        actor_role: str,
        file_name: str,
        mime_type: str,
        size_bytes: int,
        model_used: str,
        consent_confirmed: bool,
        error_code: str,
        error_message: str,
    ) -> OcrJob:
        now = utc_now()
        job = OcrJob(
            job_id=job_id,
            organization_id=organization_id,
            created_by_user_id=actor_user_id,
            status=OcrJobStatus.FAILED.value,
            document_type=DocumentType.UNKNOWN.value,
            file_name=file_name,
            mime_type=mime_type,
            size_bytes=size_bytes,
            storage_path=None,
            model_used=model_used,
            field_confidence_json={},
            missing_fields_json=[],
            ambiguous_fields_json=[],
            extraction_warnings_json=[],
            source_page=1,
            source_row=None,
            consent_confirmed=consent_confirmed,
            retention_expires_at=now + timedelta(hours=self._settings.ocr_retention_hours),
            document_purged=True,
            error_code=error_code,
            error_message=error_message,
            created_at=now,
            updated_at=now,
        )
        db.add(job)
        write_audit_log(
            db,
            action="ocr_extraction_failed",
            entity_type="ocr_job",
            entity_id=job_id,
            actor_user_id=actor_user_id,
            actor_role=actor_role,
            organization_id=organization_id,
            metadata={"error_code": error_code, "model": model_used},
        )
        db.commit()
        db.refresh(job)
        return job

    def save_extraction_job(
        self,
        db: Session,
        *,
        job_id: str,
        organization_id: str,
        actor_user_id: str,
        actor_role: str,
        file_name: str,
        mime_type: str,
        size_bytes: int,
        storage_path: Path,
        model_used: str,
        consent_confirmed: bool,
        payload: GeminiDocumentExtractionPayload,
    ) -> tuple[OcrJobResponse, list[OcrJobRecordResponse]]:
        now = utc_now()
        expires_at = now + timedelta(hours=self._settings.ocr_retention_hours)
        existing_records = load_org_comparison_records(db, organization_id=organization_id)

        consent = ConsentRecord(
            id=f"cns-{uuid.uuid4().hex[:14]}",
            user_id=actor_user_id,
            organization_id=organization_id,
            purpose=ConsentPurpose.OCR_AI_PROCESSING.value,
            granted=consent_confirmed,
            consent_version="1.0",
            captured_by_user_id=actor_user_id,
            metadata_json={"job_id": job_id, "mime_type": mime_type},
            captured_at=now,
        )
        db.add(consent)

        job = OcrJob(
            job_id=job_id,
            organization_id=organization_id,
            created_by_user_id=actor_user_id,
            status=OcrJobStatus.PENDING_REVIEW.value,
            document_type=payload.document_type.value,
            file_name=file_name,
            mime_type=mime_type,
            size_bytes=size_bytes,
            storage_path=str(storage_path),
            model_used=model_used,
            field_confidence_json=payload.field_confidence,
            missing_fields_json=payload.missing_fields,
            ambiguous_fields_json=payload.ambiguous_fields,
            extraction_warnings_json=payload.extraction_warnings,
            source_page=payload.source_page,
            source_row=payload.source_row,
            consent_confirmed=consent_confirmed,
            consent_record_id=consent.id,
            retention_expires_at=expires_at,
            document_purged=False,
            created_at=now,
            updated_at=now,
        )
        db.add(job)

        created_records: list[OcrExtractedRecord] = []
        for extracted in payload.extracted_records:
            warnings = detect_duplicates_for_record(extracted.fields, existing_records)
            rec = OcrExtractedRecord(
                record_id=f"rec-{uuid.uuid4().hex[:12]}",
                job_id=job_id,
                organization_id=organization_id,
                source_page=extracted.source_page,
                source_row=extracted.source_row,
                fields_json=extracted.fields.model_dump(),
                field_confidence_json=extracted.field_confidence,
                missing_fields_json=extracted.missing_fields,
                ambiguous_fields_json=extracted.ambiguous_fields,
                extraction_warnings_json=extracted.extraction_warnings,
                verification_state=RecordVerificationState.UNVERIFIED_MODEL_OUTPUT.value,
                verified_fields_json=[],
                duplicate_warnings_json=[w.model_dump(mode="json") for w in warnings],
                human_notes=None,
                updated_at=now,
            )
            db.add(rec)
            created_records.append(rec)

        write_audit_log(
            db,
            action="ocr_extracted_pending_review",
            entity_type="ocr_job",
            entity_id=job_id,
            actor_user_id=actor_user_id,
            actor_role=actor_role,
            organization_id=organization_id,
            metadata={
                "document_type": payload.document_type.value,
                "record_count": len(created_records),
                "model": model_used,
            },
        )
        db.commit()
        db.refresh(job)
        return self.to_job_response(job, created_records), [
            self.to_record_response(r) for r in created_records
        ]

    def patch_record(
        self,
        db: Session,
        *,
        job: OcrJob,
        record: OcrExtractedRecord,
        actor_user_id: str,
        actor_role: str,
        field_updates: dict[str, Any],
        mark_verified: bool,
        exclude_from_import: bool,
        human_notes: str | None,
    ) -> OcrJobRecordResponse:
        now = utc_now()
        merged = {**(record.fields_json or {}), **field_updates}
        validated_fields = ExtractedRecordFields.model_validate(merged)
        dumped = validated_fields.model_dump()

        missing_fields = [k for k, v in dumped.items() if v is None]
        ambiguous = [
            k for k in (record.ambiguous_fields_json or []) if k not in field_updates
        ]
        verified_fields = list(
            dict.fromkeys([*(record.verified_fields_json or []), *field_updates.keys()])
        )

        if exclude_from_import:
            state = RecordVerificationState.EXCLUDED
        elif mark_verified:
            state = RecordVerificationState.HUMAN_VERIFIED
            verified_fields = [k for k, v in dumped.items() if v is not None]
        else:
            state = RecordVerificationState.HUMAN_EDITED_UNVERIFIED

        existing_records = load_org_comparison_records(db, organization_id=job.organization_id)
        warnings = detect_duplicates_for_record(validated_fields, existing_records)

        record.fields_json = dumped
        record.missing_fields_json = missing_fields
        record.ambiguous_fields_json = ambiguous
        record.verification_state = state.value
        record.verified_fields_json = verified_fields
        record.duplicate_warnings_json = [w.model_dump(mode="json") for w in warnings]
        if human_notes is not None:
            record.human_notes = human_notes
        record.updated_at = now
        job.updated_at = now

        write_audit_log(
            db,
            action="ocr_record_edited",
            entity_type="ocr_extracted_record",
            entity_id=record.record_id,
            actor_user_id=actor_user_id,
            actor_role=actor_role,
            organization_id=job.organization_id,
            metadata={
                "job_id": job.job_id,
                "verification_state": state.value,
                "duplicate_count": len(warnings),
            },
        )
        db.commit()
        db.refresh(record)
        return self.to_record_response(record)

    def approve_job_transactionally(
        self,
        db: Session,
        *,
        job: OcrJob,
        actor_user_id: str,
        actor_role: str,
        duplicate_warnings_acknowledged: bool,
        selected_record_ids: list[str] | None = None,
        reviewer_notes: str | None = None,
    ) -> tuple[list[str], list[str], bool, datetime]:
        db.refresh(job, with_for_update=True)
        if job.status != OcrJobStatus.PENDING_REVIEW.value:
            raise ValueError(f"Job cannot be approved from status '{job.status}'.")

        records = list(
            db.scalars(
                select(OcrExtractedRecord)
                .where(OcrExtractedRecord.job_id == job.job_id)
                .order_by(
                    OcrExtractedRecord.source_page.asc(),
                    OcrExtractedRecord.source_row.asc(),
                    OcrExtractedRecord.record_id.asc(),
                )
            ).all()
        )
        selected_set = set(selected_record_ids) if selected_record_ids is not None else None
        to_import: list[OcrExtractedRecord] = []
        skipped_ids: list[str] = []

        for rec in records:
            if rec.verification_state == RecordVerificationState.EXCLUDED.value:
                skipped_ids.append(rec.record_id)
                continue
            if selected_set is not None and rec.record_id not in selected_set:
                skipped_ids.append(rec.record_id)
                continue
            to_import.append(rec)

        if not to_import:
            raise ValueError("No eligible extracted records selected for import.")

        has_duplicates = any(len(r.duplicate_warnings_json or []) > 0 for r in to_import)
        if has_duplicates and not duplicate_warnings_acknowledged:
            raise PermissionError(
                "Duplicate warnings detected on selected records. "
                "Explicitly acknowledge duplicate warnings before approving import "
                "(records are never auto-merged)."
            )

        now = utc_now()
        imported_ids: list[str] = []

        # Pre-load shelter lookup by normalized name for linking if shelter matches
        shelters_by_norm: dict[str, Shelter] = {}
        for sh in db.scalars(select(Shelter).where(Shelter.organization_id == job.organization_id)).all():
            shelters_by_norm[normalize_name_for_matching(sh.name)] = sh

        try:
            for rec in to_import:
                fields = ExtractedRecordFields.model_validate(rec.fields_json)
                if not fields.full_name and not fields.beneficiary_reference:
                    raise ValueError(
                        f"Record {rec.record_id} must contain at least full_name or "
                        "beneficiary_reference before import."
                    )

                matched_shelter = (
                    shelters_by_norm.get(normalize_name_for_matching(fields.shelter))
                    if fields.shelter
                    else None
                )

                # Preserve unique reference_code even if duplicate was acknowledged (never auto-merge!)
                candidate_ref = (fields.beneficiary_reference or "").strip()
                if not candidate_ref:
                    ref_code = generate_reference_code("AB")
                else:
                    exists = db.scalar(
                        select(Beneficiary.id).where(Beneficiary.reference_code == candidate_ref)
                    )
                    ref_code = (
                        f"{candidate_ref}-IMP-{uuid.uuid4().hex[:6].upper()}"
                        if exists is not None
                        else candidate_ref
                    )

                display_name = fields.full_name or candidate_ref
                ben_id = f"ben-{uuid.uuid4().hex[:14]}"
                beneficiary = Beneficiary(
                    id=ben_id,
                    reference_code=ref_code,
                    organization_id=job.organization_id,
                    shelter_id=matched_shelter.id if matched_shelter else None,
                    full_name=display_name,
                    normalized_name=normalize_name_for_matching(display_name),
                    phone_number=fields.phone_number,
                    is_verified=True,
                    source_ocr_job_id=job.job_id,
                    source_ocr_record_id=rec.record_id,
                    created_by_user_id=actor_user_id,
                    created_at=now,
                    updated_at=now,
                )
                db.add(beneficiary)
                db.flush()

                if fields.family_size is not None or fields.shelter:
                    family = Family(
                        id=f"fam-{uuid.uuid4().hex[:14]}",
                        reference_code=generate_reference_code("FAM"),
                        beneficiary_id=ben_id,
                        organization_id=job.organization_id,
                        shelter_id=matched_shelter.id if matched_shelter else None,
                        family_name=display_name,
                        head_of_household_name=display_name,
                        household_size=fields.family_size or 1,
                        special_notes=(
                            f"Imported from OCR job {job.job_id}"
                            + (f" (shelter: {fields.shelter})" if fields.shelter else "")
                        ),
                        created_at=now,
                        updated_at=now,
                    )
                    db.add(family)

                aid_id: str | None = None
                if fields.aid_category:
                    delivery_date = date.today()
                    if fields.aid_delivery_date:
                        try:
                            delivery_date = date.fromisoformat(fields.aid_delivery_date[:10])
                        except ValueError:
                            delivery_date = date.today()
                    aid_id = f"aid-{uuid.uuid4().hex[:14]}"
                    aid_record = AidRecord(
                        id=aid_id,
                        reference_code=generate_reference_code("AID"),
                        beneficiary_id=ben_id,
                        organization_id=job.organization_id,
                        shelter_id=matched_shelter.id if matched_shelter else None,
                        aid_category=fields.aid_category,
                        quantity=1,
                        unit="package",
                        delivery_date=delivery_date,
                        notes=fields.record_status or "Imported via human-approved OCR review",
                        delivered_by_user_id=actor_user_id,
                        duplicate_override_acknowledged=duplicate_warnings_acknowledged,
                        source_ocr_job_id=job.job_id,
                        source_ocr_record_id=rec.record_id,
                        created_at=now,
                    )
                    db.add(aid_record)

                rec.verification_state = RecordVerificationState.IMPORTED.value
                rec.imported_beneficiary_id = ben_id
                rec.imported_aid_record_id = aid_id
                rec.updated_at = now
                imported_ids.append(ben_id)

            purged = self.purge_file(job.storage_path)
            job.status = OcrJobStatus.APPROVED.value
            job.document_purged = purged
            job.storage_path = None
            job.updated_at = now

            write_audit_log(
                db,
                action="ocr_job_approved_and_imported",
                entity_type="ocr_job",
                entity_id=job.job_id,
                actor_user_id=actor_user_id,
                actor_role=actor_role,
                organization_id=job.organization_id,
                metadata={
                    "imported_count": len(imported_ids),
                    "skipped_count": len(skipped_ids),
                    "duplicate_acknowledged": duplicate_warnings_acknowledged,
                    "has_notes": bool(reviewer_notes),
                },
            )
            db.commit()
            return imported_ids, skipped_ids, purged, now
        except Exception:
            db.rollback()
            raise

    def cancel_job(
        self,
        db: Session,
        *,
        job: OcrJob,
        actor_user_id: str,
        actor_role: str,
    ) -> tuple[bool, datetime]:
        if job.status == OcrJobStatus.APPROVED.value:
            raise ValueError("Cannot cancel an already approved OCR job.")
        now = utc_now()
        purged = self.purge_file(job.storage_path)
        job.status = OcrJobStatus.CANCELLED.value
        job.document_purged = purged
        job.storage_path = None
        job.updated_at = now
        write_audit_log(
            db,
            action="ocr_job_cancelled",
            entity_type="ocr_job",
            entity_id=job.job_id,
            actor_user_id=actor_user_id,
            actor_role=actor_role,
            organization_id=job.organization_id,
            metadata={"document_purged": purged},
        )
        db.commit()
        return purged, now

    def purge_expired_documents(
        self,
        db: Session,
        *,
        as_of: datetime | None = None,
    ) -> int:
        cutoff = as_of or utc_now()
        jobs = list(
            db.scalars(
                select(OcrJob).where(
                    OcrJob.document_purged.is_(False),
                    OcrJob.retention_expires_at <= cutoff,
                )
            ).all()
        )
        purged_count = 0
        now = utc_now()
        for job in jobs:
            if self.purge_file(job.storage_path):
                job.document_purged = True
                job.storage_path = None
                job.updated_at = now
                purged_count += 1
        db.commit()
        return purged_count

    @staticmethod
    def to_record_response(record: OcrExtractedRecord) -> OcrJobRecordResponse:
        return OcrJobRecordResponse(
            record_id=record.record_id,
            job_id=record.job_id,
            source_page=record.source_page,
            source_row=record.source_row,
            fields=ExtractedRecordFields.model_validate(record.fields_json or {}),
            field_confidence=dict(record.field_confidence_json or {}),
            missing_fields=list(record.missing_fields_json or []),
            ambiguous_fields=list(record.ambiguous_fields_json or []),
            extraction_warnings=list(record.extraction_warnings_json or []),
            verification_state=RecordVerificationState(record.verification_state),
            verified_fields=list(record.verified_fields_json or []),
            duplicate_warnings=[
                OcrDuplicateWarningSchema.model_validate(item)
                for item in (record.duplicate_warnings_json or [])
            ],
            human_notes=record.human_notes,
            updated_at=record.updated_at,
        )

    @staticmethod
    def to_job_response(
        job: OcrJob,
        records: list[OcrExtractedRecord] | None = None,
    ) -> OcrJobResponse:
        rec_list = records if records is not None else list(job.records)
        dup_count = sum(len(r.duplicate_warnings_json or []) for r in rec_list)
        return OcrJobResponse(
            job_id=job.job_id,
            organization_id=job.organization_id,
            status=OcrJobStatus(job.status),
            document_type=DocumentType(job.document_type),
            file_name=job.file_name,
            mime_type=job.mime_type,
            size_bytes=job.size_bytes,
            model_used=job.model_used,
            extracted_record_count=len(rec_list),
            duplicate_warning_count=dup_count,
            field_confidence=dict(job.field_confidence_json or {}),
            missing_fields=list(job.missing_fields_json or []),
            ambiguous_fields=list(job.ambiguous_fields_json or []),
            extraction_warnings=list(job.extraction_warnings_json or []),
            source_page=job.source_page,
            source_row=job.source_row,
            consent_confirmed=job.consent_confirmed,
            retention_expires_at=job.retention_expires_at,
            document_purged=job.document_purged,
            error_code=job.error_code,
            error_message=job.error_message,
            created_at=job.created_at,
            updated_at=job.updated_at,
        )
