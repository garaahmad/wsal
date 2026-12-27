# AccessBridge — Unified Mobile & Backend API Contract

This document defines the exact API contract consumed by the AccessBridge Flutter Smart & Offline modules (`lib/smart_features/`) and implemented by the reusable Gemini AI Document Intelligence backend module (`backend/gemini_ocr/`), together with primary-backend dependencies and Render deployment requirements.

> **Base URL**: Configured via `--dart-define=API_BASE_URL` (e.g. `https://<service>.onrender.com/api/v1`).  
> **Auth**: All endpoints below reuse Core Flutter's `DioClient` (`Authorization: Bearer <token>` + single-flight `401` refresh). No secondary user system or client-side AI API key exists.

---

## 1. Implementation Ownership Matrix

| Domain | Endpoints | Implemented in `feature/flutter-smart-features` | Main AccessBridge Backend Dependency |
|---|---|---|---|
| **Gemini OCR Document Intelligence** | `POST /api/v1/ocr/extract`, `GET /api/v1/ocr/jobs/{job_id}`, `GET /api/v1/ocr/jobs/{job_id}/records`, `PATCH /api/v1/ocr/jobs/{job_id}/records/{record_id}`, `POST /api/v1/ocr/jobs/{job_id}/approve`, `POST /api/v1/ocr/jobs/{job_id}/cancel` | Flutter UI/repo **AND** reusable backend service (`GeminiOcrService`), router (`create_ocr_router`), PostgreSQL adapter (`PostgresOcrRepository`), migration (`001_gemini_ocr_tables.sql`) | Mount router into primary FastAPI app, inject primary `get_current_user`, inject primary PostgreSQL connection pool + beneficiary/aid table hooks, apply migration |
| **AI Complaint Formatter** | `POST /api/v1/ai/complaints/format`, `POST /api/v1/complaints` | Flutter bilingual UI, draft review/approval gate, offline fallback | **Requires Main Backend** (server-side Gemini formatting endpoint + complaint persistence with `Idempotency-Key`) |
| **Duplicate Detection** | `GET /api/v1/duplicates/warnings`, `PATCH /api/v1/duplicates/warnings/{id}/review` | Flutter review UI, SQLite cache, OCR duplicate engine (`duplicate_detector.py`) | **Requires Main Backend** (expose org-scoped duplicate warnings & human review status update with `auto_merge: false`) |
| **Offline Synchronization** | `POST /api/v1/beneficiaries`, `POST /api/v1/needs`, `POST /api/v1/service-requests` | Flutter SQLite store, FIFO idempotent sync engine, retry backoff, 409 conflict UI | **Requires Main Backend** (honor `Idempotency-Key` header, return `409` with `server_snapshot` & `server_version`, optionally attach `duplicate_warnings`) |
| **QR Security** | `POST /api/v1/qr/token`, `POST /api/v1/qr/verify` | Flutter non-PII opaque token guard, QR painter, camera scanner + permission UI | **Requires Main Backend** (issue short-lived opaque non-PII tokens & verify `valid`/`invalid`/`expired`/`revoked`) |
| **Coverage Analytics** | `GET /api/v1/analytics/coverage` | Flutter charts (strict Delivered vs. Planned separation) + SQLite offline cache | **Requires Main Backend** (aggregate registered families, covered/uncovered needs, separate delivered vs. planned aid, duplicate counts, data quality) |
| **Notifications** | `GET /api/v1/notifications`, `PATCH /api/v1/notifications/{id}/read`, `POST /api/v1/notifications/read-all`, `POST /api/v1/notifications/devices` *(push only if credentials exist)* | Flutter Smart Notifications inbox, Core Notification screen link, offline read queue, disabled push bridge | **Requires Main Backend** (persist user notifications & read states) |
| **Operational Map** | `GET /api/v1/locations/operational` | Flutter `flutter_map` + offline list + strict public/operational privacy filter | **Requires Main Backend** (return authorized public/operational shelters, service points, and org offices only) |

---

## 2. Gemini AI Document Intelligence Endpoints (Implemented Service + Router)

See [`GEMINI_OCR_DOCUMENTATION.md`](GEMINI_OCR_DOCUMENTATION.md) for full JSON payload examples, duplicate rules, and privacy/retention policies.

| Method & Path | Request | Response (`2xx`) | Status Codes |
|---|---|---|---|
| `POST /api/v1/ocr/extract` | `multipart/form-data`: `document` (JPEG/PNG/WEBP/HEIC/HEIF/PDF, ≤15 MB), `consent_confirmed=true`, optional `document_hint` | `201`: `{ job: OcrJobResponse, extracted_records: OcrJobRecordResponse[] }` (`auto_imported: false`, `confidence_is_verified_fact: false`) | `201`, `400`, `401`, `403`, `413`, `415`, `429`, `502`, `503`, `504` |
| `GET /api/v1/ocr/jobs/{job_id}` | Path `job_id` | `200`: `OcrJobResponse` | `200`, `401`, `403`, `404` |
| `GET /api/v1/ocr/jobs/{job_id}/records` | Path `job_id` | `200`: `{ job_id, document_type, status, records: OcrJobRecordResponse[] }` | `200`, `401`, `403`, `404` |
| `PATCH /api/v1/ocr/jobs/{job_id}/records/{record_id}` | JSON `{ fields: {...}, mark_verified: bool, exclude_from_import: bool, human_notes?: str }` | `200`: updated `OcrJobRecordResponse` with refreshed `duplicate_warnings` | `200`, `401`, `403`, `404`, `409`, `422` |
| `POST /api/v1/ocr/jobs/{job_id}/approve` | JSON `{ human_approved: true, duplicate_warnings_acknowledged: bool, record_ids?: str[], reviewer_notes?: str }` | `200`: `{ job_id, status: "approved", imported_count, imported_record_ids, skipped_record_ids, auto_merged_count: 0, document_purged: true, approved_at }` | `200`, `400`, `401`, `403`, `404`, `409`, `422` |
| `POST /api/v1/ocr/jobs/{job_id}/cancel` | Path `job_id` | `200`: `{ job_id, status: "cancelled", document_purged: true, cancelled_at }` | `200`, `401`, `403`, `404`, `409` |

---

## 3. AI Complaint Formatter Contract (`lib/smart_features/ai_complaint/`)

### `POST /api/v1/ai/complaints/format` *(Main Backend Required)*
- **Request**:
  ```json
  {
    "text": "احنا عيلة من ٦ أفراد في مركز إيواء الشاطئ بدون مياه شرب منذ خمسة أيام.",
    "language": "ar-PS",
    "strict_facts_only": true,
    "no_eligibility_determination": true
  }
  ```
- **Response (`200 OK`)**:
  ```json
  {
    "draft": {
      "title": "انقطاع مياه الشرب في مركز إيواء الشاطئ",
      "category": "Water & Sanitation (WASH)",
      "description": "أسرة مكونة من 6 أفراد في مركز إيواء الشاطئ تبلغ عن انقطاع مياه الشرب لمدة خمسة أيام.",
      "suggested_urgency": "high",
      "suggested_responsible_organization": "WASH Cluster / Local Water Unit",
      "requested_action": "توفير مياه شرب عاجلة لمركز الإيواء.",
      "language": "ar-PS",
      "advisory_notice": "AI formatting organizes your statement only and does not determine humanitarian eligibility."
    }
  }
  ```

### `POST /api/v1/complaints` *(Main Backend Required)*
- **Headers**: `Authorization: Bearer <token>`, `Idempotency-Key: <uuid-v4>`
- **Request**:
  ```json
  {
    "title": "...",
    "category": "...",
    "description": "...",
    "urgency": "low|medium|high|critical",
    "responsible_organization": "...",
    "requested_action": "...",
    "original_statement": "...",
    "language": "ar-PS|en",
    "user_approved": true
  }
  ```
- **Response (`201 Created`)**: `{ "id": "cmp-123" }`

---

## 4. Duplicate Detection Contract (`lib/smart_features/duplicate_detection/`)

### `GET /api/v1/duplicates/warnings` *(Main Backend Required)*
- **Response (`200 OK`)**:
  ```json
  {
    "warnings": [
      {
        "id": "dup-77",
        "warning_type": "duplicate_beneficiary|repeated_aid",
        "review_status": "pending_review|flagged_duplicate|confirmed_distinct|escalated",
        "confidence": 0.94,
        "summary": "Potential repeated food parcel detected.",
        "source_record": {},
        "matching_records": [
          {
            "record_id": "aid-501",
            "record_type": "aid_delivery",
            "display_name": "Al-Najar Family",
            "matched_fields": ["family_id", "aid_type"],
            "match_score": 0.94,
            "shelter_or_organization": "Al-Amal Shelter",
            "aid_type": "Food Parcel",
            "last_aid_date": "2026-12-20T00:00:00Z"
          }
        ],
        "created_at": "2026-12-27T11:00:00Z",
        "updated_at": "2026-12-27T11:00:00Z"
      }
    ]
  }
  ```

### `PATCH /api/v1/duplicates/warnings/{warning_id}/review` *(Main Backend Required)*
- **Headers**: `Idempotency-Key: <uuid-v4>`
- **Request**: `{ "review_status": "flagged_duplicate|confirmed_distinct|escalated", "auto_merge": false, "review_notes": "..." }`

---

## 5. Offline Synchronization Contract (`lib/smart_features/offline/`)

- **Endpoints**: `POST /api/v1/beneficiaries`, `POST /api/v1/needs`, `POST /api/v1/service-requests` *(Main Backend Required)*
- **Headers**: `Authorization: Bearer <token>`, `Idempotency-Key: <uuid-v4>`
- **Success (`200`/`201`)**:
  ```json
  {
    "id": "srv-ben-77",
    "version": "v1",
    "duplicate_warnings": []
  }
  ```
- **Conflict (`409 Conflict`)** — triggers human conflict dialog; server data is NEVER silently overwritten:
  ```json
  {
    "message": "Record updated concurrently on server.",
    "server_version": "v2",
    "server_snapshot": { "full_name": "...", "shelter_code": "SH-04", "version": "v2" },
    "duplicate_warnings": []
  }
  ```

---

## 6. QR Security Contract (`lib/smart_features/qr_security/`)

### `POST /api/v1/qr/token` *(Main Backend Required)*
- **Request**: `{ "purpose": "aid_distribution_checkin", "include_pii": false }`
- **Response (`200 OK`)**: `{ "token": "abqr_v1.<opaque-token>", "expires_at": "2026-12-27T15:00:00Z", "purpose": "aid_distribution_checkin", "reference_code": "PASS-2026-88" }`
- Client rejects any token containing PII (9-digit national IDs, phones, emails, names, JSON objects).

### `POST /api/v1/qr/verify` *(Main Backend Required)*
- **Request**: `{ "token": "abqr_v1.<opaque-token>" }`
- **Response (`200 OK`)**: `{ "status": "valid|invalid|expired|revoked", "message": "...", "verification_id": "ver-1", "entitlement_reference": "PASS-2026-88", "service_point_name": "North Clinic", "expires_at": "2026-12-27T15:00:00Z" }`

---

## 7. Coverage Analytics Contract (`lib/smart_features/analytics/`)

### `GET /api/v1/analytics/coverage` *(Main Backend Required)*
- **Response (`200 OK`)**:
  ```json
  {
    "registered_families": 1240,
    "covered_needs": 810,
    "uncovered_needs": 430,
    "actual_delivered_aid_total": 620,
    "planned_aid_total": 950,
    "potential_duplicate_beneficiaries": 19,
    "potential_repeated_aid": 7,
    "aid_by_sector": [
      { "sector": "Food", "delivered_units": 300, "planned_units": 450 }
    ],
    "data_quality": {
      "completeness_rate": 0.92,
      "verified_records": 1140,
      "records_with_missing_fields": 100,
      "pending_ocr_reviews": 14
    },
    "generated_at": "2026-12-27T12:00:00Z"
  }
  ```

---

## 8. Smart Notifications & Operational Map Contracts

- **Notifications** *(Main Backend Required)*:
  - `GET /api/v1/notifications` -> `{ "notifications": [{ "id", "title", "body", "category", "is_read", "route_target", "created_at", "metadata" }] }`
  - `PATCH /api/v1/notifications/{id}/read` -> `{ "is_read": true }`
  - `POST /api/v1/notifications/read-all` -> `{ "mark_all_read": true }`
- **Operational Map** *(Main Backend Required)*:
  - `GET /api/v1/locations/operational?scope=authorized_operational` -> `{ "locations": [{ "id", "name", "type": "shelter|service_point|humanitarian_organization", "latitude", "longitude", "availability": "open|limited|full|temporarily_closed", "visibility": "public|operational", "services_offered": [] }] }`
  - Client strictly filters out any record without `visibility in {"public", "operational", "authorized_operational"}` or with `is_private_residence: true`.

---

## 9. Render Deployment Requirements (Primary Backend Unification)

1. **Single Primary PostgreSQL Database Only**: Run [`backend/gemini_ocr/migrations/001_gemini_ocr_tables.sql`](backend/gemini_ocr/migrations/001_gemini_ocr_tables.sql) on the primary AccessBridge Render PostgreSQL database. Do **not** provision a second standalone database.
2. **Backend Environment Variables on Render**:
   - `GEMINI_API_KEY` *(secret, server-only)*
   - `GEMINI_MODEL` *(e.g. `gemini-2.5-flash`)*
   - `GEMINI_TIMEOUT_SECONDS` *(e.g. `45`)*
   - `OCR_RETENTION_HOURS` *(e.g. `24`)*
   - `OCR_STORAGE_DIR` *(e.g. `/tmp/accessbridge_ocr_private` — ephemeral non-public temp directory; files are purged immediately after failure/cancel/approval and via scheduled retention purge)*
   - `OCR_ALLOW_DEV_TOKEN_AUTH=false` *(enforces primary backend auth dependency)*
3. **Primary Backend Wiring**:
   - Mount `create_ocr_router(service=..., auth_dependency=adapt_primary_auth_dependency(get_current_user))` onto the primary FastAPI app.
   - Inject `PostgresOcrRepository` using the primary backend's PostgreSQL connection pool and beneficiary/aid table hooks.
   - Schedule periodic `service.purge_expired_documents(...)` (e.g., Render Cron Job calling `POST /api/v1/ocr/retention/purge` with a `super_admin` service token).
