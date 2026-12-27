# AccessBridge — Gemini AI Document Intelligence (`GEMINI_OCR_DOCUMENTATION.md`)

## 1. Overview & Architecture

AccessBridge uses **Google Gemini** via the official **`google-genai` Python SDK** on the backend as the primary document intelligence engine for humanitarian forms, tables, multi-page PDFs, scanned Arabic documents, and English records.

```
[Flutter Android App]
   │  Camera / Gallery / PDF Picker + Explicit AI Consent
   │  (ZERO Gemini API keys in Flutter)
   ▼  Multipart Upload (Bearer Auth)
[FastAPI Backend: backend/gemini_ocr/app/]
   ├─ Auth & Org Isolation (401/403 RBAC + organization_id scoping)
   ├─ Magic-Byte File Signature, MIME & Size Validation
   ├─ Private Non-Public Temporary Upload Vault (0600, TTL retention)
   ├─ Official Google GenAI SDK (`google-genai`)
   │     ├─ `GEMINI_API_KEY` (backend env only)
   │     ├─ `GEMINI_MODEL` (configurable, e.g. `gemini-2.5-flash`)
   │     ├─ `response_mime_type="application/json"` + strict Pydantic `response_schema`
   │     └─ Configurable timeouts + rate-limit/5xx retries (zero fabricated outputs)
   ├─ Strict Schema Validation (`GeminiDocumentExtractionPayload`, `extra="forbid"`)
   ├─ Arabic-Aware Duplicate Detection (never auto-merges!)
   └─ Transactional SQLite Import on Explicit Human Approval + Immediate File Purge
```

### Key Guardrails
- **Gemini Only on Backend**: `GEMINI_API_KEY` and `GEMINI_MODEL` are read strictly from backend environment variables (`backend/gemini_ocr/app/config.py`). Flutter never stores or transmits any AI key.
- **Verbatim Arabic Preservation**: System instructions and validation preserve Arabic names and text exactly as written without transliteration. Normalization is performed strictly in-memory during duplicate similarity comparisons.
- **No Guessing Missing Values**: Absent or unreadable fields return `null` and are listed in `missing_fields`. Poor-quality/uncertain fields are flagged in `ambiguous_fields` and `extraction_warnings`.
- **Model Confidence vs. Verified Facts**: Every extracted record starts in `verification_state: "unverified_model_output"` with `confidence_is_verified_fact: false` and a mandatory `confidence_disclaimer`.
- **Never Auto-Import / Never Auto-Merge**: Extraction always stops at `status: "pending_review"`. Importing requires explicit `POST /api/v1/ocr/jobs/{job_id}/approve` with `human_approved: true` (and `duplicate_warnings_acknowledged: true` when duplicates exist). Every duplicate warning enforces `auto_merge_allowed: false` and every approval enforces `auto_merged_count: 0`.
- **No Fabricated Production Results**: If `GEMINI_API_KEY` is missing or the Gemini API fails, the backend returns an explicit HTTP error (`503` / `429` / `504` / `502`) and purges the uploaded binary immediately.

---

## 2. Backend Configuration (`backend/gemini_ocr/.env.example`)

| Environment Variable | Default | Purpose |
|---|---|---|
| `GEMINI_API_KEY` | *(required)* | Google Gemini API key (backend only — never expose in Flutter or logs) |
| `GEMINI_MODEL` | `gemini-2.5-flash` | Gemini model identifier passed to `google-genai` |
| `GEMINI_TIMEOUT_SECONDS` | `45` | Per-attempt request timeout in seconds |
| `GEMINI_MAX_RETRIES` | `2` | Retries on Gemini `429` rate limits / `5xx` transient errors |
| `OCR_MAX_FILE_SIZE_BYTES` | `15728640` (15 MB) | Max uploaded document size |
| `OCR_DATABASE_PATH` | `./data/accessbridge_ocr.db` | SQLite transactional database path |
| `OCR_STORAGE_DIR` | `./data/private_uploads` | Private (`0700`) non-public temporary upload directory |
| `OCR_RETENTION_HOURS` | `24` | Max retention window before unapproved temporary files are purged |
| `OCR_REQUIRE_EXPLICIT_CONSENT` | `true` | Enforces `consent_confirmed=true` before sending documents to Gemini |
| `ACCESSBRIDGE_AUTH_SECRET` | *(configure in prod)* | Signing secret for AccessBridge Bearer auth tokens |

### Supported Document Types (`document_type`)
- `family_registration_list`
- `humanitarian_aid_distribution_list`
- `shelter_population_record`
- `medical_accessibility_needs_list`
- `educational_service_record`
- `legal_assistance_record`
- `organization_spreadsheet_pdf`
- `scanned_arabic_document`
- `english_document`
- `unknown`

### Canonical Structured Fields (`fields`)
`full_name`, `beneficiary_reference`, `family_size`, `shelter`, `phone_number`, `need_category`, `aid_category`, `aid_delivery_date`, `organization_name`, `record_status`.

---

## 3. API Endpoints & Actual Schemas

All endpoints require `Authorization: Bearer <token>` from an authorized staff role (`super_admin`, `organization_manager`, `shelter_manager`, or `field_worker`). Every job is strictly scoped to `organization_id`.

### 3.1 `POST /api/v1/ocr/extract`
Uploads an image (`image/jpeg`, `image/png`, `image/webp`, `image/heic`, `image/heif`) or multi-page PDF (`application/pdf`), validates magic bytes & size, sends it to Google Gemini, validates structured JSON, runs duplicate detection, and stores an unapproved review job.

**Request (`multipart/form-data`):**
- `document` (file, required)
- `consent_confirmed` (boolean string `"true"`, required when `OCR_REQUIRE_EXPLICIT_CONSENT=true`)
- `document_hint` (optional string matching `DocumentType`)

**Response (`201 Created`):**
```json
{
  "job": {
    "job_id": "job-4a92c1e8b30f4c12",
    "organization_id": "org-gaza-relief",
    "status": "pending_review",
    "document_type": "scanned_arabic_document",
    "file_name": "arabic_scan.jpg",
    "mime_type": "image/jpeg",
    "size_bytes": 184220,
    "model_used": "gemini-2.5-flash",
    "extracted_record_count": 1,
    "duplicate_warning_count": 1,
    "field_confidence": {
      "full_name": 0.96,
      "shelter": 0.91
    },
    "missing_fields": ["phone_number", "aid_delivery_date"],
    "ambiguous_fields": [],
    "extraction_warnings": [],
    "source_page": 1,
    "source_row": 1,
    "confidence_disclaimer": "Model confidence scores are AI estimates only and do NOT represent verified humanitarian facts. Human review and explicit approval are mandatory before import.",
    "auto_imported": false,
    "consent_confirmed": true,
    "retention_expires_at": "2026-12-28T12:00:00Z",
    "document_purged": false,
    "error_code": null,
    "error_message": null,
    "created_at": "2026-12-27T12:00:00Z",
    "updated_at": "2026-12-27T12:00:00Z"
  },
  "extracted_records": [
    {
      "record_id": "rec-a1b2c3d4e5f6",
      "job_id": "job-4a92c1e8b30f4c12",
      "source_page": 1,
      "source_row": 1,
      "fields": {
        "full_name": "أحمد محمود العبدالله",
        "beneficiary_reference": "BEN-PS-1001",
        "family_size": 6,
        "shelter": "مركز إيواء الشاطئ",
        "phone_number": null,
        "need_category": "مياه صالحة للشرب",
        "aid_category": null,
        "aid_delivery_date": null,
        "organization_name": "جمعية الإغاثة الميدانية",
        "record_status": "pending"
      },
      "field_confidence": {
        "full_name": 0.96,
        "shelter": 0.91
      },
      "missing_fields": ["phone_number", "aid_category", "aid_delivery_date"],
      "ambiguous_fields": [],
      "extraction_warnings": [],
      "verification_state": "unverified_model_output",
      "verified_fields": [],
      "duplicate_warnings": [
        {
          "warning_id": "dup-8f31a2c4b5d6",
          "reason": "similar_name",
          "existing_record_id": "ab-90a1b2c3d4e5",
          "existing_display_name": "أحمد محمود العبدالله",
          "existing_beneficiary_reference": "BEN-PS-0999",
          "existing_shelter": "مركز إيواء الشاطئ",
          "existing_aid_category": null,
          "existing_aid_delivery_date": null,
          "matched_fields": ["full_name", "shelter"],
          "match_score": 1.0,
          "summary": "Similar beneficiary name found in existing records. Verify whether this is the same individual — no auto-merge.",
          "auto_merge_allowed": false
        }
      ],
      "human_notes": null,
      "confidence_is_verified_fact": false,
      "updated_at": "2026-12-27T12:00:00Z"
    }
  ]
}
```

**Error Codes:** `400` (missing consent / empty / corrupted magic bytes), `401` (unauthorized), `403` (role/org forbidden), `413` (oversized), `415` (unsupported MIME), `429` (`gemini_rate_limited`), `502` (`gemini_invalid_json` / `gemini_api_failure`), `503` (`gemini_not_configured`), `504` (`gemini_timeout`).

### 3.2 `GET /api/v1/ocr/jobs/{job_id}`
Returns the `OcrJobResponse` metadata, status, aggregate confidence/warnings, and purge state for an organization-owned job.

### 3.3 `GET /api/v1/ocr/jobs/{job_id}/records`
Returns all extracted records ordered by `(source_page, source_row)` along with per-record confidence, missing/ambiguous fields, verification state, and duplicate warnings:
```json
{
  "job_id": "job-4a92c1e8b30f4c12",
  "document_type": "organization_spreadsheet_pdf",
  "status": "pending_review",
  "records": [ "...OcrJobRecordResponse[]" ]
}
```

### 3.4 `PATCH /api/v1/ocr/jobs/{job_id}/records/{record_id}`
Applies human edits to an extracted record while `status == "pending_review"`, updates `missing_fields` / `ambiguous_fields` / `verified_fields`, and **immediately re-runs duplicate detection** against existing AccessBridge records.

**Request (`application/json`):**
```json
{
  "fields": {
    "phone_number": "+970598000333",
    "family_size": 6
  },
  "mark_verified": true,
  "exclude_from_import": false,
  "human_notes": "Confirmed family size with shelter coordinator."
}
```
**Response (`200 OK`):** Updated `OcrJobRecordResponse`.

### 3.5 `POST /api/v1/ocr/jobs/{job_id}/approve`
Imports reviewed records into `accessbridge_records` inside a **single atomic SQLite transaction** and immediately purges the temporary uploaded document file.

**Request (`application/json`):**
```json
{
  "human_approved": true,
  "duplicate_warnings_acknowledged": true,
  "record_ids": null,
  "reviewer_notes": "Verified against distribution ledger."
}
```
**Response (`200 OK`):**
```json
{
  "job_id": "job-4a92c1e8b30f4c12",
  "status": "approved",
  "imported_count": 2,
  "imported_record_ids": ["ab-11aa22bb33cc", "ab-44dd55ee66ff"],
  "skipped_record_ids": [],
  "auto_merged_count": 0,
  "document_purged": true,
  "approved_at": "2026-12-27T12:10:00Z"
}
```

### 3.6 `POST /api/v1/ocr/jobs/{job_id}/cancel`
Cancels an unapproved job and immediately deletes the uploaded binary from private storage.

**Response (`200 OK`):**
```json
{
  "job_id": "job-4a92c1e8b30f4c12",
  "status": "cancelled",
  "document_purged": true,
  "cancelled_at": "2026-12-27T12:08:00Z"
}
```

---

## 4. Duplicate Detection Rules

`backend/gemini_ocr/app/duplicate_detector.py` compares each extracted record against existing records in the same `organization_id`:
1. **`exact_beneficiary_reference`**: Case-insensitive exact reference match (`match_score = 1.0`).
2. **`similar_name`**: Arabic-aware normalization (`أ/إ/آ -> ا`, `ة -> ه`, `ى -> ي`, stripping diacritics/tatweel) + `SequenceMatcher >= 0.78`. Original Arabic text in extracted records is never modified.
3. **`similar_family_info`**: Normalized phone number match OR matching shelter + `family_size`.
4. **`potential_duplicate_aid`**: Same beneficiary signal (reference, name `>= 0.80`, or phone) + identical `aid_category` within a 14-day window.

Records are **never automatically merged** (`auto_merge_allowed: false`).

---

## 5. Security, Privacy, Retention & Deletion Policy

1. **Authorization & Org Isolation**: All routes require Bearer authentication; `beneficiary` role is denied (`403`); cross-organization access is rejected (`403`).
2. **Upload Validation**: Enforces strict MIME allowlist, size ceiling (15 MB default), non-empty check, and binary magic-byte header validation (`%PDF-`, JPEG `FF D8 FF`, PNG `89 50 4E 47`, WEBP `RIFF..WEBP`, HEIC `ftyp`).
3. **Consent Before External AI**: `consent_confirmed=true` is mandatory before forwarding sensitive humanitarian files to Gemini.
4. **Private Storage Only**: Uploaded files are written to `OCR_STORAGE_DIR` (`0700` directory, `0600` file mode) and never exposed over any static/public URL.
5. **Retention & Deletion**:
   - Failed extractions: temporary file purged **immediately**.
   - Approved imports: temporary file purged **immediately** upon transaction commit.
   - Cancelled jobs: temporary file purged **immediately**.
   - Abandoned unapproved jobs: purged automatically after `OCR_RETENTION_HOURS` (default 24h) via `storage.purge_expired_documents()` / `POST /api/v1/ocr/retention/purge` (`super_admin`).
6. **Zero PII in Logs**: `app/logging_utils.py` whitelists strictly non-PII operational metadata (`job_id`, `organization_id`, `mime_type`, `size_bytes`, `model`, `latency_ms`, `error_code`, `status`). Document text, names, phone numbers, and API keys are never logged.

---

## 6. Primary AccessBridge Backend Unification (PostgreSQL & Primary Auth)

The Gemini OCR module is cleanly split so it mounts directly inside the **primary AccessBridge backend** without creating a second production database or user system:

- **Domain Service (`backend/gemini_ocr/app/service.py`)**: `GeminiOcrService` encapsulates all extraction, consent, validation, duplicate detection, review, transactional import, and purge logic independently of HTTP routing.
- **Mountable Router (`backend/gemini_ocr/app/router.py`)**: `create_ocr_router(service=..., auth_dependency=...)` exposes all 6 `/api/v1/ocr/*` endpoints as a standard FastAPI `APIRouter`.
- **Primary Auth Adapter (`backend/gemini_ocr/app/auth.py`)**: `adapt_primary_auth_dependency(main_backend_get_current_user)` maps the primary backend's verified user/role/organization principal into `VerifiedActorContext`. Standalone dev token auth (`OCR_ALLOW_DEV_TOKEN_AUTH`) defaults to `false` so production cannot run without primary auth.
- **Primary PostgreSQL Adapter (`backend/gemini_ocr/app/postgres_repository.py`)**: `PostgresOcrRepository` implements `OcrPersistencePort` using the primary backend's injected PostgreSQL connection factory and transactional `existing_records_loader` / `record_importer` hooks. Apply [`backend/gemini_ocr/migrations/001_gemini_ocr_tables.sql`](backend/gemini_ocr/migrations/001_gemini_ocr_tables.sql) to the primary PostgreSQL database.
- **SQLite Test Fixtures (`backend/gemini_ocr/app/storage.py`)**: `SqliteOcrRepository` (`OcrStorageRepository`) remains strictly for local automated `pytest` verification.

```python
from app import (
    GeminiOcrService,
    GoogleGeminiDocumentExtractor,
    PostgresOcrRepository,
    Settings,
    adapt_primary_auth_dependency,
    create_ocr_router,
)

settings = Settings.from_env()
pg_repo = PostgresOcrRepository(
    settings=settings,
    connection_factory=primary_db.get_connection,
    existing_records_loader=primary_beneficiary_repo.load_org_records_for_dedup,
    record_importer=primary_beneficiary_repo.insert_approved_ocr_record,
)
ocr_service = GeminiOcrService(
    settings=settings,
    extractor=GoogleGeminiDocumentExtractor(settings),
    persistence=pg_repo,
)
primary_fastapi_app.include_router(
    create_ocr_router(
        service=ocr_service,
        auth_dependency=adapt_primary_auth_dependency(primary_auth.get_current_user),
    )
)
```

---

## 7. Flutter Mobile Integration Guide

The Flutter OCR module lives in `lib/smart_features/ocr_import/` and consumes Core Flutter's authenticated `Dio` via `smartDioProvider`:

1. **Endpoints** (`lib/smart_features/core/contracts/smart_endpoints.dart`):
   - `SmartEndpoints.ocrExtract` (`/ocr/extract`)
   - `SmartEndpoints.ocrJob(jobId)` (`/ocr/jobs/{job_id}`)
   - `SmartEndpoints.ocrJobRecords(jobId)` (`/ocr/jobs/{job_id}/records`)
   - `SmartEndpoints.ocrJobRecord(jobId, recordId)` (`/ocr/jobs/{job_id}/records/{record_id}`)
   - `SmartEndpoints.ocrJobApprove(jobId)` (`/ocr/jobs/{job_id}/approve`)
   - `SmartEndpoints.ocrJobCancel(jobId)` (`/ocr/jobs/{job_id}/cancel`)
2. **Mobile UI (`OcrImportScreen`)** supports:
   - Camera capture (`image_picker` + runtime camera permission check)
   - Gallery image upload (`image_picker` + media permission check)
   - Multi-page PDF selection (`file_picker`)
   - Mandatory operator consent checkbox before uploading
   - Extraction progress indicator, error banner, and one-tap **Retry Extraction**
   - Multi-record preview with `source_page`/`source_row`, Arabic RTL editing, model confidence vs. verified badge, missing & ambiguous indicators, and inline `PATCH` ("Save & Re-check")
   - Duplicate warnings cards + acknowledgement checkbox + **Approve & Import** / **Cancel & Purge**

---

## 7. Running Backend & Tests

```bash
# Backend setup & tests
cd backend/gemini_ocr
uv venv .venv
uv pip install --python .venv/bin/python -e ".[dev]"
.venv/bin/pytest -v

# Start backend locally (requires real backend GEMINI_API_KEY)
export GEMINI_API_KEY="your-key"
export GEMINI_MODEL="gemini-2.5-flash"
.venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000

# Flutter analysis & tests
cd ../..
flutter analyze
flutter test -r expanded
```
