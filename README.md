# AccessBridge — Smart Mobile & Offline-First Modules (`feature/flutter-smart-features`)

Native Android Flutter modules implementing AccessBridge's offline-first persistence, idempotent synchronization, backend-orchestrated AI complaint formatting, OCR document import and review, duplicate warnings, secure QR verification, smart notifications, coverage analytics, and operational humanitarian map.

## Architectural Principles

- **Isolated Module Boundary (`lib/smart_features/`)**: All smart and offline-first modules live under `lib/smart_features/` with matching unit/widget tests in `test/smart_features/`, preventing merge conflicts with Core Flutter (`feature/flutter`) and Feature CRUD (`feature/flutter-features`) branches.
- **Zero Auth / Networking Duplication**: Smart modules consume Core Flutter's authenticated `Dio` instance through `SmartApiClient` (`DioSmartApiClient`) and `smartDioProvider`. No duplicate token storage, login UI, or auth refresh interceptors exist in this module.
- **No AI API Keys in Flutter**: Every AI complaint formatting and OCR extraction call goes strictly through the authenticated AccessBridge backend (`API_BASE_URL`).
- **Human-in-the-Loop Safety Guardrails**:
  - AI complaint drafts never invent facts or determine humanitarian eligibility and require explicit user review and approval before submission.
  - OCR records are never automatically imported; missing required fields and duplicate warnings must be resolved and confirmed by an operator.
  - Duplicate beneficiary and repeated-aid warnings never auto-merge records.
  - HTTP `409 Conflict` sync responses preserve both the local submission and server snapshot without silently overwriting server data.
  - QR codes only encode opaque short-lived verification tokens and block any sensitive PII.
  - Map coordinates are restricted to authorized public or operational shelters, service points, and humanitarian organizations.

---

## Module Overview

| Feature | Directory | Key Capabilities |
|---|---|---|
| **Offline-First Storage & Sync** | `lib/smart_features/offline/` | SQLite (`sqflite`) tables (`offline_records`, `sync_queue`, `duplicate_warnings`, `cached_notifications`, `cached_snapshots`), offline beneficiary/needs/service forms, FIFO idempotent `OfflineSyncEngine` (`Idempotency-Key` header), exponential retry backoff, concurrency lock, and explicit 409 conflict resolution |
| **AI Complaint Formatter** | `lib/smart_features/ai_complaint/` | Palestinian Arabic (RTL `ar-PS`) & English (LTR `en`) input, backend `/ai/complaints/format`, editable 6-field structured draft (`title`, `category`, `description`, `suggestedUrgency`, `suggestedResponsibleOrganization`, `requestedAction`), mandatory approval gate, offline queue fallback |
| **OCR Document Import** | `lib/smart_features/ocr_import/` | Gallery image picker, PDF picker (`file_picker`), camera capture (`image_picker`) with Android runtime permissions, multipart upload validation, OCR text preview, missing-field badges, duplicate warnings, mandatory human review before `/ocr/documents/import` |
| **Duplicate Detection** | `lib/smart_features/duplicate_detection/` | Possible duplicate beneficiary records & potential repeated aid warnings, matching record details & confidence scores, review status workflow (`pending_review`, `confirmed_distinct`, `flagged_duplicate`, `escalated`) — zero auto-merge |
| **QR Security** | `lib/smart_features/qr_security/` | Camera permission handling, live Android QR scanning (`mobile_scanner`), standards-compliant QR display (`qr`), strict non-PII opaque token guard (`QrTokenPolicy`), backend verification handling `valid`, `invalid`, `expired`, and `revoked` states |
| **Smart Notifications** | `lib/smart_features/notifications/` | In-app notification inbox, unread badge & filter, offline-cached read/unread sync, deep-link route navigation, conditional `PushNotificationBridge` (disabled cleanly when push credentials/infrastructure are absent) |
| **Coverage Analytics** | `lib/smart_features/analytics/` | Mobile visualizations (`fl_chart`) for registered families, covered vs. uncovered needs, potential duplicates, data quality, and grouped aid distribution clearly distinguishing **Actual Delivered Aid** from **Planned Aid** |
| **Operational Map** | `lib/smart_features/map_integration/` | `flutter_map` interactive map + offline list toggle for shelters, service points, humanitarian organizations, and service availability; filters out private residential locations |

---

## Integrating with Core Flutter (`feature/flutter`)

Mount smart routes into Core Flutter's `GoRouter` and override `smartDioProvider` with Core Flutter's authenticated `DioClient.dio`:

```dart
ProviderScope(
  overrides: [
    smartDioProvider.overrideWith((ref) => ref.watch(dioClientProvider).dio),
  ],
  child: const AccessBridgeApp(),
);
```

Register routes in Core Flutter's router:

```dart
GoRouter(
  routes: [
    ...coreRoutes,
    ...SmartFeaturesRouter.buildFeatureRoutes(),
  ],
);
```

### Expected Backend Endpoints (relative to `API_BASE_URL`)

| Endpoint | Method | Purpose |
|---|---|---|
| `/ai/complaints/format` | `POST` | Format Palestinian Arabic or English complaint text into an advisory structured draft |
| `/complaints` | `POST` | Submit user-approved complaint (`Idempotency-Key` supported) |
| `/ocr/extract` | `POST` (multipart) | Upload image/PDF to backend Google Gemini Document Intelligence (requires consent) |
| `/ocr/jobs/:job_id` | `GET` | Fetch Gemini OCR job status, confidence disclaimer & metadata |
| `/ocr/jobs/:job_id/records` | `GET` | List extracted records with page/row provenance & duplicate warnings |
| `/ocr/jobs/:job_id/records/:record_id` | `PATCH` | Save human field edits and re-run duplicate detection |
| `/ocr/jobs/:job_id/approve` | `POST` | Transactionally import human-approved records (`auto_merged_count: 0`) & purge upload |
| `/ocr/jobs/:job_id/cancel` | `POST` | Cancel unapproved job and purge temporary uploaded file |

See [`GEMINI_OCR_DOCUMENTATION.md`](GEMINI_OCR_DOCUMENTATION.md) for full Gemini SDK integration, request/response schemas, retention policies, and backend setup (`backend/gemini_ocr/`).
| `/duplicates/warnings` | `GET` | Fetch duplicate beneficiary & repeated-aid warnings |
| `/duplicates/warnings/:id/review` | `PATCH` | Record human review status (`auto_merge: false`) |
| `/beneficiaries` | `POST` | Sync offline beneficiary registrations (`Idempotency-Key` supported) |
| `/needs` | `POST` | Sync offline needs registrations (`Idempotency-Key` supported) |
| `/service-requests` | `POST` | Sync offline service requests (`Idempotency-Key` supported) |
| `/qr/token` | `POST` | Issue short-lived opaque non-PII QR token for display |
| `/qr/verify` | `POST` | Verify scanned opaque QR token (`valid`, `invalid`, `expired`, `revoked`) |
| `/notifications` | `GET` | Fetch user notifications |
| `/notifications/:id/read` | `PATCH` | Mark a notification read |
| `/notifications/read-all` | `POST` | Mark all notifications read |
| `/analytics/coverage` | `GET` | Fetch coverage, delivered vs. planned aid, duplicates & data quality |
| `/locations/operational` | `GET` | Fetch authorized public/operational shelters, service points & orgs |

---

## Android Configuration & Permissions

`android/app/src/main/AndroidManifest.xml` declares:
- `INTERNET` & `ACCESS_NETWORK_STATE` (backend sync & connectivity monitoring)
- `CAMERA` (QR scanning and OCR camera capture; runtime permission checked via `SmartPermissionGateway`)
- `READ_MEDIA_IMAGES` & legacy `READ_EXTERNAL_STORAGE` (`maxSdkVersion="32"`) for OCR image selection

Push notifications (`firebase_messaging`) are intentionally **not** auto-initialized because no Firebase credentials (`android/app/google-services.json`) exist in this repository. Override `pushNotificationBridgeProvider` once push credentials and infrastructure are provisioned.

---

## Running & Testing

```bash
# Install dependencies
flutter pub get

# Static analysis
flutter analyze

# Run full automated test suite (SQLite FFI, sync engine, AI, OCR, QR, notifications, analytics, map)
flutter test

# Run standalone smart modules app against local backend
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1
```
