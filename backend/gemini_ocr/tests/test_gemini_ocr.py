"""Comprehensive test suite for AccessBridge Gemini AI Document Intelligence.

Covers:
- Arabic scanned documents (verbatim Arabic preservation)
- English documents
- Multi-page PDFs & tables
- Missing fields (never guessed, returned as null)
- Poor-quality images (ambiguous fields & extraction warnings)
- Invalid documents (empty, bad MIME, oversized, spoofed magic bytes, missing consent)
- Gemini API failures (missing key, 429 rate limit, timeout, upstream error)
- Invalid JSON responses (malformed JSON, schema violations)
- Duplicate records (exact ref, similar Arabic name, family info, potential duplicate aid)
- Review, edit (PATCH), transactional approve, cancel & retention purge
- Unauthorized & cross-organization access + PII-free logging
"""

from __future__ import annotations

import logging
from datetime import datetime, timedelta, timezone
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

from app.auth import create_signed_token
from app.config import Settings
from app.gemini_client import (
    GeminiInvalidJsonError,
    GeminiRateLimitError,
    GeminiTimeoutError,
    GeminiUpstreamApiError,
    GoogleGeminiDocumentExtractor,
)
from app.logging_utils import get_safe_logger, log_safe_event
from app.main import create_app
from app.schemas import (
    DocumentType,
    ExtractedRecordFields,
    GeminiDocumentExtractionPayload,
    GeminiExtractedRecord,
)
from app.storage import OcrStorageRepository

VALID_JPEG_BYTES = b"\xff\xd8\xff\xe0\x00\x10JFIF\x00\x01\x01\x00\x00\x01\x00\x01\x00\x00"
VALID_PNG_BYTES = b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR\x00\x00\x00\x01"
VALID_PDF_BYTES = b"%PDF-1.7\n1 0 obj\n<< /Type /Catalog >>\nendobj\n%%EOF\n"


class StubGeminiExtractor:
    """Test double injecting controlled Gemini extraction payloads or SDK errors."""

    def __init__(
        self,
        *,
        payload: GeminiDocumentExtractionPayload | None = None,
        error: Exception | None = None,
        model_name: str = "gemini-2.5-flash",
    ) -> None:
        self._payload = payload
        self._error = error
        self._model_name = model_name
        self.calls: list[dict[str, object]] = []

    @property
    def model_name(self) -> str:
        return self._model_name

    async def extract_document(
        self,
        *,
        file_bytes: bytes,
        mime_type: str,
        document_hint: str | None = None,
        job_id: str | None = None,
        organization_id: str | None = None,
    ) -> GeminiDocumentExtractionPayload:
        self.calls.append(
            {
                "size": len(file_bytes),
                "mime_type": mime_type,
                "document_hint": document_hint,
                "job_id": job_id,
                "organization_id": organization_id,
            }
        )
        if self._error is not None:
            raise self._error
        assert self._payload is not None
        return self._payload


def _build_test_env(
    tmp_path: Path,
    *,
    extractor: object | None = None,
    gemini_api_key: str = "",
    max_file_size_bytes: int = 15 * 1024 * 1024,
) -> tuple[TestClient, OcrStorageRepository, Settings]:
    settings = Settings(
        gemini_api_key=gemini_api_key,
        gemini_model="gemini-2.5-flash",
        gemini_timeout_seconds=10.0,
        gemini_max_retries=1,
        max_file_size_bytes=max_file_size_bytes,
        database_path=tmp_path / "ocr_test.db",
        private_storage_dir=tmp_path / "private_uploads",
        retention_hours=24,
        require_explicit_consent=True,
        auth_secret="test-secret-key",
    )
    storage = OcrStorageRepository(settings)
    app = create_app(settings=settings, extractor=extractor, storage=storage)  # type: ignore[arg-type]
    return TestClient(app), storage, settings


def _auth_header(
    settings: Settings,
    *,
    user_id: str = "worker-1",
    organization_id: str = "org-gaza-relief",
    role: str = "field_worker",
) -> dict[str, str]:
    token = create_signed_token(
        user_id=user_id,
        organization_id=organization_id,
        role=role,
        secret=settings.auth_secret,
    )
    return {"Authorization": f"Bearer {token}"}


def test_arabic_scanned_document_preserves_arabic_verbatim_and_missing_nulls(
    tmp_path: Path,
) -> None:
    payload = GeminiDocumentExtractionPayload(
        document_type=DocumentType.SCANNED_ARABIC_DOCUMENT,
        source_page=1,
        source_row=1,
        field_confidence={"full_name": 0.96, "shelter": 0.91, "family_size": 0.89},
        missing_fields=["phone_number", "aid_delivery_date"],
        ambiguous_fields=[],
        extraction_warnings=[],
        extracted_records=[
            GeminiExtractedRecord(
                source_page=1,
                source_row=1,
                fields=ExtractedRecordFields(
                    full_name="أحمد محمود العبدالله",
                    beneficiary_reference="BEN-PS-1001",
                    family_size=6,
                    shelter="مركز إيواء الشاطئ",
                    phone_number=None,
                    need_category="مياه صالحة للشرب",
                    aid_category=None,
                    aid_delivery_date=None,
                    organization_name="جمعية الإغاثة الميدانية",
                    record_status="pending",
                ),
                field_confidence={"full_name": 0.96, "shelter": 0.91},
                missing_fields=["phone_number", "aid_category", "aid_delivery_date"],
            )
        ],
    )
    client, storage, settings = _build_test_env(
        tmp_path, extractor=StubGeminiExtractor(payload=payload)
    )

    resp = client.post(
        "/api/v1/ocr/extract",
        headers=_auth_header(settings),
        files={"document": ("arabic_scan.jpg", VALID_JPEG_BYTES, "image/jpeg")},
        data={"consent_confirmed": "true", "document_hint": "scanned_arabic_document"},
    )
    assert resp.status_code == 201
    body = resp.json()
    assert body["job"]["document_type"] == "scanned_arabic_document"
    assert body["job"]["status"] == "pending_review"
    assert body["job"]["auto_imported"] is False
    rec = body["extracted_records"][0]
    assert rec["fields"]["full_name"] == "أحمد محمود العبدالله"
    assert rec["fields"]["shelter"] == "مركز إيواء الشاطئ"
    assert rec["fields"]["phone_number"] is None
    assert rec["fields"]["aid_delivery_date"] is None
    assert "phone_number" in rec["missing_fields"]
    assert rec["confidence_is_verified_fact"] is False
    assert rec["verification_state"] == "unverified_model_output"

    # Unapproved records MUST NOT be in accessbridge_records automatically
    assert storage.get_existing_org_records("org-gaza-relief") == []


def test_english_document_and_multipage_pdf_table_workflow(tmp_path: Path) -> None:
    payload = GeminiDocumentExtractionPayload(
        document_type=DocumentType.ORGANIZATION_SPREADSHEET_PDF,
        source_page=1,
        source_row=1,
        field_confidence={"full_name": 0.95, "aid_category": 0.93},
        extracted_records=[
            GeminiExtractedRecord(
                source_page=1,
                source_row=1,
                fields=ExtractedRecordFields(
                    full_name="Mariam Al-Khateeb",
                    beneficiary_reference="REF-201",
                    family_size=4,
                    shelter="Al-Amal School Shelter",
                    phone_number="+970599111222",
                    need_category="medical",
                    aid_category="insulin_kit",
                    aid_delivery_date="2026-12-20",
                    organization_name="Palestine Medical Aid",
                    record_status="delivered",
                ),
                field_confidence={"full_name": 0.98, "aid_delivery_date": 0.95},
            ),
            GeminiExtractedRecord(
                source_page=2,
                source_row=14,
                fields=ExtractedRecordFields(
                    full_name="Yousef Nassar",
                    beneficiary_reference="REF-202",
                    family_size=5,
                    shelter="Khan Younis Clinic",
                    need_category="legal_aid",
                    organization_name="Legal Protection Unit",
                    record_status="open",
                ),
                field_confidence={"full_name": 0.94, "need_category": 0.91},
            ),
        ],
    )
    client, storage, settings = _build_test_env(
        tmp_path, extractor=StubGeminiExtractor(payload=payload)
    )
    headers = _auth_header(settings)

    extract = client.post(
        "/api/v1/ocr/extract",
        headers=headers,
        files={"document": ("distribution_table.pdf", VALID_PDF_BYTES, "application/pdf")},
        data={"consent_confirmed": "true"},
    )
    assert extract.status_code == 201
    job_id = extract.json()["job"]["job_id"]

    # GET /jobs/{job_id} & GET /jobs/{job_id}/records
    job_resp = client.get(f"/api/v1/ocr/jobs/{job_id}", headers=headers)
    assert job_resp.status_code == 200
    assert job_resp.json()["extracted_record_count"] == 2

    records_resp = client.get(f"/api/v1/ocr/jobs/{job_id}/records", headers=headers)
    assert records_resp.status_code == 200
    records = records_resp.json()["records"]
    assert [(r["source_page"], r["source_row"]) for r in records] == [(1, 1), (2, 14)]

    # PATCH edit second record
    rec2_id = records[1]["record_id"]
    patch_resp = client.patch(
        f"/api/v1/ocr/jobs/{job_id}/records/{rec2_id}",
        headers=headers,
        json={
            "fields": {"phone_number": "+970598000333", "family_size": 6},
            "mark_verified": True,
            "human_notes": "Confirmed family size with shelter coordinator.",
        },
    )
    assert patch_resp.status_code == 200
    assert patch_resp.json()["fields"]["family_size"] == 6
    assert patch_resp.json()["verification_state"] == "human_verified"
    assert "phone_number" not in patch_resp.json()["missing_fields"]

    # Approve with human_approved=False MUST fail
    bad_approve = client.post(
        f"/api/v1/ocr/jobs/{job_id}/approve",
        headers=headers,
        json={"human_approved": False},
    )
    assert bad_approve.status_code == 400

    # Approve transactionally with human_approved=True
    approve = client.post(
        f"/api/v1/ocr/jobs/{job_id}/approve",
        headers=headers,
        json={"human_approved": True, "reviewer_notes": "Verified against ledger"},
    )
    assert approve.status_code == 200
    approve_body = approve.json()
    assert approve_body["imported_count"] == 2
    assert approve_body["auto_merged_count"] == 0
    assert approve_body["document_purged"] is True
    assert len(storage.get_existing_org_records("org-gaza-relief")) == 2


def test_poor_quality_image_flags_ambiguous_fields_and_warnings(tmp_path: Path) -> None:
    payload = GeminiDocumentExtractionPayload(
        document_type=DocumentType.MEDICAL_ACCESSIBILITY_NEEDS_LIST,
        source_page=1,
        field_confidence={"full_name": 0.48, "phone_number": 0.31},
        missing_fields=["beneficiary_reference"],
        ambiguous_fields=["full_name", "phone_number"],
        extraction_warnings=[
            "Image blur and low contrast detected in rows 1-2; manual verification required."
        ],
        extracted_records=[
            GeminiExtractedRecord(
                source_page=1,
                source_row=1,
                fields=ExtractedRecordFields(
                    full_name="سالم ع...",
                    phone_number=None,
                    need_category="wheelchair_accessibility",
                ),
                field_confidence={"full_name": 0.48},
                ambiguous_fields=["full_name", "phone_number"],
                extraction_warnings=["Last name smudged; phone unreadable so returned null."],
            )
        ],
    )
    client, _, settings = _build_test_env(
        tmp_path, extractor=StubGeminiExtractor(payload=payload)
    )
    resp = client.post(
        "/api/v1/ocr/extract",
        headers=_auth_header(settings),
        files={"document": ("blurry_photo.png", VALID_PNG_BYTES, "image/png")},
        data={"consent_confirmed": "true"},
    )
    assert resp.status_code == 201
    data = resp.json()
    assert "full_name" in data["job"]["ambiguous_fields"]
    assert len(data["job"]["extraction_warnings"]) == 1
    rec = data["extracted_records"][0]
    assert rec["fields"]["phone_number"] is None
    assert "phone_number" in rec["ambiguous_fields"]


def test_duplicate_detection_all_four_categories_and_no_auto_merge(
    tmp_path: Path,
) -> None:
    payload = GeminiDocumentExtractionPayload(
        document_type=DocumentType.HUMANITARIAN_AID_DISTRIBUTION_LIST,
        source_page=1,
        extracted_records=[
            # 1. Exact beneficiary reference match
            GeminiExtractedRecord(
                source_page=1,
                source_row=1,
                fields=ExtractedRecordFields(
                    full_name="Completely Different Spelling",
                    beneficiary_reference="BEN-EXACT-99",
                ),
            ),
            # 2. Similar Arabic name (normalized alef/teh marbuta)
            GeminiExtractedRecord(
                source_page=1,
                source_row=2,
                fields=ExtractedRecordFields(
                    full_name="احمد حسن النجار",
                    shelter="مركز النور",
                ),
            ),
            # 3. Similar family info (shelter + family_size)
            GeminiExtractedRecord(
                source_page=1,
                source_row=3,
                fields=ExtractedRecordFields(
                    full_name="خالد منصور",
                    shelter="مخيم البريج",
                    family_size=8,
                ),
            ),
            # 4. Potential duplicate aid within 14-day window
            GeminiExtractedRecord(
                source_page=1,
                source_row=4,
                fields=ExtractedRecordFields(
                    full_name="فاطمة العوضي",
                    beneficiary_reference="BEN-AID-55",
                    aid_category="food_parcel",
                    aid_delivery_date="2026-12-24",
                ),
            ),
        ],
    )
    client, storage, settings = _build_test_env(
        tmp_path, extractor=StubGeminiExtractor(payload=payload)
    )
    # Seed existing records in org-gaza-relief
    storage.seed_existing_record(
        organization_id="org-gaza-relief",
        full_name="Original Ref Holder",
        beneficiary_reference="BEN-EXACT-99",
    )
    storage.seed_existing_record(
        organization_id="org-gaza-relief",
        full_name="أحمد حسن النجار",
        shelter="مركز النور",
    )
    storage.seed_existing_record(
        organization_id="org-gaza-relief",
        full_name="محمود عيسى",
        shelter="مخيم البريج",
        family_size=8,
    )
    storage.seed_existing_record(
        organization_id="org-gaza-relief",
        full_name="فاطمة العوضي",
        beneficiary_reference="BEN-AID-55",
        aid_category="food_parcel",
        aid_delivery_date="2026-12-20",
    )

    headers = _auth_header(settings)
    resp = client.post(
        "/api/v1/ocr/extract",
        headers=headers,
        files={"document": ("aid_list.pdf", VALID_PDF_BYTES, "application/pdf")},
        data={"consent_confirmed": "true"},
    )
    assert resp.status_code == 201
    records = resp.json()["extracted_records"]
    reasons = [r["duplicate_warnings"][0]["reason"] for r in records]
    assert reasons == [
        "exact_beneficiary_reference",
        "similar_name",
        "similar_family_info",
        "potential_duplicate_aid",
    ]
    for r in records:
        assert r["duplicate_warnings"][0]["auto_merge_allowed"] is False

    job_id = resp.json()["job"]["job_id"]

    # Approving without acknowledging duplicates MUST return 409
    blocked = client.post(
        f"/api/v1/ocr/jobs/{job_id}/approve",
        headers=headers,
        json={"human_approved": True, "duplicate_warnings_acknowledged": False},
    )
    assert blocked.status_code == 409

    # Approving WITH acknowledgement imports separately without merging existing 4 records
    approved = client.post(
        f"/api/v1/ocr/jobs/{job_id}/approve",
        headers=headers,
        json={"human_approved": True, "duplicate_warnings_acknowledged": True},
    )
    assert approved.status_code == 200
    assert approved.json()["auto_merged_count"] == 0
    assert len(storage.get_existing_org_records("org-gaza-relief")) == 8


def test_invalid_documents_rejected_before_calling_gemini(tmp_path: Path) -> None:
    stub = StubGeminiExtractor(
        payload=GeminiDocumentExtractionPayload(
            document_type=DocumentType.ENGLISH_DOCUMENT
        )
    )
    client, _, settings = _build_test_env(
        tmp_path, extractor=stub, max_file_size_bytes=2048
    )
    headers = _auth_header(settings)

    # Missing explicit AI consent -> 400
    r_consent = client.post(
        "/api/v1/ocr/extract",
        headers=headers,
        files={"document": ("doc.pdf", VALID_PDF_BYTES, "application/pdf")},
        data={"consent_confirmed": "false"},
    )
    assert r_consent.status_code == 400

    # Unsupported MIME type -> 415
    r_mime = client.post(
        "/api/v1/ocr/extract",
        headers=headers,
        files={"document": ("script.exe", b"MZ\x90\x00", "application/x-msdownload")},
        data={"consent_confirmed": "true"},
    )
    assert r_mime.status_code == 415

    # Empty file -> 400
    r_empty = client.post(
        "/api/v1/ocr/extract",
        headers=headers,
        files={"document": ("empty.pdf", b"", "application/pdf")},
        data={"consent_confirmed": "true"},
    )
    assert r_empty.status_code == 400

    # Oversized file -> 413
    r_large = client.post(
        "/api/v1/ocr/extract",
        headers=headers,
        files={"document": ("huge.pdf", b"%PDF-" + b"A" * 4096, "application/pdf")},
        data={"consent_confirmed": "true"},
    )
    assert r_large.status_code == 413

    # Spoofed/corrupted binary content (claims PDF, contains plain text) -> 400
    r_corrupt = client.post(
        "/api/v1/ocr/extract",
        headers=headers,
        files={"document": ("fake.pdf", b"not-a-real-pdf", "application/pdf")},
        data={"consent_confirmed": "true"},
    )
    assert r_corrupt.status_code == 400

    assert len(stub.calls) == 0


def test_gemini_api_failures_and_unconfigured_key_never_fabricate_results(
    tmp_path: Path,
) -> None:
    # 1. Production GoogleGeminiDocumentExtractor without GEMINI_API_KEY -> 503
    client_no_key, _, settings_no_key = _build_test_env(
        tmp_path / "nokey", extractor=None, gemini_api_key=""
    )
    r_nokey = client_no_key.post(
        "/api/v1/ocr/extract",
        headers=_auth_header(settings_no_key),
        files={"document": ("form.jpg", VALID_JPEG_BYTES, "image/jpeg")},
        data={"consent_confirmed": "true"},
    )
    assert r_nokey.status_code == 503
    assert r_nokey.json()["detail"]["code"] == "gemini_not_configured"
    assert list((tmp_path / "nokey" / "private_uploads").glob("*")) == []

    # 2. Rate limit -> 429
    client_rl, _, settings_rl = _build_test_env(
        tmp_path / "rl",
        extractor=StubGeminiExtractor(
            error=GeminiRateLimitError("Rate limit exceeded.")
        ),
    )
    r_rl = client_rl.post(
        "/api/v1/ocr/extract",
        headers=_auth_header(settings_rl),
        files={"document": ("form.jpg", VALID_JPEG_BYTES, "image/jpeg")},
        data={"consent_confirmed": "true"},
    )
    assert r_rl.status_code == 429

    # 3. Timeout -> 504
    client_to, _, settings_to = _build_test_env(
        tmp_path / "to",
        extractor=StubGeminiExtractor(error=GeminiTimeoutError("Timed out.")),
    )
    r_to = client_to.post(
        "/api/v1/ocr/extract",
        headers=_auth_header(settings_to),
        files={"document": ("form.jpg", VALID_JPEG_BYTES, "image/jpeg")},
        data={"consent_confirmed": "true"},
    )
    assert r_to.status_code == 504

    # 4. Upstream API failure -> 502
    client_err, _, settings_err = _build_test_env(
        tmp_path / "err",
        extractor=StubGeminiExtractor(error=GeminiUpstreamApiError("Upstream 500")),
    )
    r_err = client_err.post(
        "/api/v1/ocr/extract",
        headers=_auth_header(settings_err),
        files={"document": ("form.jpg", VALID_JPEG_BYTES, "image/jpeg")},
        data={"consent_confirmed": "true"},
    )
    assert r_err.status_code == 502


def test_invalid_gemini_json_responses_rejected_by_strict_schema() -> None:
    with pytest.raises(GeminiInvalidJsonError):
        GoogleGeminiDocumentExtractor.validate_raw_response("not json at all")

    with pytest.raises(GeminiInvalidJsonError):
        GoogleGeminiDocumentExtractor.validate_raw_response("[1, 2, 3]")

    # Out-of-range confidence > 1.0 rejected
    with pytest.raises(GeminiInvalidJsonError):
        GoogleGeminiDocumentExtractor.validate_raw_response(
            '{"document_type":"english_document","field_confidence":{"full_name":1.5}}'
        )

    # Extra unexpected top-level keys rejected (`extra="forbid"`)
    with pytest.raises(GeminiInvalidJsonError):
        GoogleGeminiDocumentExtractor.validate_raw_response(
            '{"document_type":"english_document","hallucinated_key":true}'
        )


def test_unauthorized_access_org_isolation_cancel_and_retention_purge(
    tmp_path: Path,
) -> None:
    payload = GeminiDocumentExtractionPayload(
        document_type=DocumentType.SHELTER_POPULATION_RECORD,
        source_page=1,
        extracted_records=[
            GeminiExtractedRecord(
                source_page=1,
                source_row=1,
                fields=ExtractedRecordFields(full_name="Huda Rami", family_size=3),
            )
        ],
    )
    client, storage, settings = _build_test_env(
        tmp_path, extractor=StubGeminiExtractor(payload=payload)
    )

    # No auth header -> 401
    r_unauth = client.post(
        "/api/v1/ocr/extract",
        files={"document": ("doc.jpg", VALID_JPEG_BYTES, "image/jpeg")},
        data={"consent_confirmed": "true"},
    )
    assert r_unauth.status_code == 401

    # Beneficiary role forbidden from staff OCR upload -> 403
    r_ben = client.post(
        "/api/v1/ocr/extract",
        headers=_auth_header(settings, role="beneficiary"),
        files={"document": ("doc.jpg", VALID_JPEG_BYTES, "image/jpeg")},
        data={"consent_confirmed": "true"},
    )
    assert r_ben.status_code == 403

    # Org A uploads document
    org_a_headers = _auth_header(settings, organization_id="org-alpha")
    org_b_headers = _auth_header(settings, organization_id="org-beta")
    created = client.post(
        "/api/v1/ocr/extract",
        headers=org_a_headers,
        files={"document": ("shelter.jpg", VALID_JPEG_BYTES, "image/jpeg")},
        data={"consent_confirmed": "true"},
    )
    assert created.status_code == 201
    job_id = created.json()["job"]["job_id"]
    rec_id = created.json()["extracted_records"][0]["record_id"]

    # Org B MUST NOT access Org A's job, records, patch, approve, or cancel -> 403
    assert client.get(f"/api/v1/ocr/jobs/{job_id}", headers=org_b_headers).status_code == 403
    assert (
        client.get(f"/api/v1/ocr/jobs/{job_id}/records", headers=org_b_headers).status_code
        == 403
    )
    assert (
        client.patch(
            f"/api/v1/ocr/jobs/{job_id}/records/{rec_id}",
            headers=org_b_headers,
            json={"fields": {"shelter": "Hijacked"}},
        ).status_code
        == 403
    )
    assert (
        client.post(
            f"/api/v1/ocr/jobs/{job_id}/approve",
            headers=org_b_headers,
            json={"human_approved": True},
        ).status_code
        == 403
    )
    assert (
        client.post(f"/api/v1/ocr/jobs/{job_id}/cancel", headers=org_b_headers).status_code
        == 403
    )

    # Org A cancels job -> file purged immediately
    cancel = client.post(f"/api/v1/ocr/jobs/{job_id}/cancel", headers=org_a_headers)
    assert cancel.status_code == 200
    assert cancel.json()["status"] == "cancelled"
    assert cancel.json()["document_purged"] is True
    assert list((tmp_path / "private_uploads").glob("*")) == []

    # Retention purge cleans up expired unapproved uploads
    created2 = client.post(
        "/api/v1/ocr/extract",
        headers=org_a_headers,
        files={"document": ("expire_me.jpg", VALID_JPEG_BYTES, "image/jpeg")},
        data={"consent_confirmed": "true"},
    )
    assert created2.status_code == 201
    assert len(list((tmp_path / "private_uploads").glob("*"))) == 1
    purged = storage.purge_expired_documents(
        as_of=datetime.now(timezone.utc) + timedelta(hours=25)
    )
    assert purged == 1
    assert list((tmp_path / "private_uploads").glob("*")) == []


def test_pii_never_logged_by_safe_logger() -> None:
    logger = get_safe_logger("test.pii.guard")
    entry = log_safe_event(
        logger,
        logging.INFO,
        "test_event",
        job_id="job-123",
        organization_id="org-alpha",
        full_name="أحمد العبدالله",
        phone_number="+970599123456",
        document_bytes="RAW SECRET DOCUMENT",
        gemini_api_key="AIzaSuperSecret",
    )
    assert entry == {
        "event": "test_event",
        "job_id": "job-123",
        "organization_id": "org-alpha",
    }
