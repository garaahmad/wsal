# AccessBridge (Flutter Mobile Application & Gemini AI Document Intelligence)

AccessBridge is a native Android Flutter application built with a feature-first clean architecture, Material 3 design system, English (LTR) and Arabic (RTL) localization, encrypted session persistence, role-aware navigation, offline-first SQLite synchronization, and Google Gemini AI Document Intelligence.

## Architecture

```text
lib/
  core/
    config/         # Environment-driven AppConfig (--dart-define=API_BASE_URL)
    constants/      # App constants & REST API endpoints
    errors/         # Typed AppException hierarchy & Dio ErrorMapper
    localization/   # English (LTR) & Arabic (RTL) localization + persisted locale
    network/        # Centralized DioClient, AuthInterceptor (401 refresh), ErrorInterceptor
    routing/        # GoRouter configuration, RouteNames, pure RoleGuard (Core + /smart/*)
    security/       # FlutterSecureStorage (Android KeyStore AES-GCM) & TokenManager
    theme/          # Material 3 light/dark palette, typography, and component themes
    widgets/        # Reusable buttons, inputs, cards, dialogs, loading, error & empty states
  features/
    auth/           # Login, registration, logout, session restore, token refresh, validators
    onboarding/     # First-run onboarding carousel with live EN/AR language toggle
    dashboard/      # Adaptive shell + 5 role-specific dashboards + access-denied screen
    profile/        # User profile & Settings (language, theme, security/env status)
    notifications/  # Notification center integrated with Smart Notifications backend sync
  shared/
    models/         # UserRole & UserModel
    providers/      # Riverpod dependency injection & ThemeMode provider
    services/       # SessionEventBus (401 expiry / 403 forbidden signals)
  smart_features/   # Isolated Smart Mobile & Offline-First modules wired into Core Dio/Router
    core/           # SmartApiClient (wraps Core DioClient), endpoints, permissions, providers
    offline/        # SQLite persistence, offline forms, FIFO idempotent sync & 409 conflicts
    ai_complaint/   # Palestinian Arabic (RTL) & English AI complaint formatter + approval gate
    ocr_import/     # Gemini AI 6-endpoint OCR upload, review, PATCH editing & approval UI
    duplicate_detection/ # Beneficiary & repeated-aid warnings (manual review only, no auto-merge)
    qr_security/    # Opaque non-PII QR display, camera scanner & backend verification
    notifications/  # Backend-synced Smart Notifications + SQLite cache + conditional push bridge
    analytics/      # Delivered vs. Planned Aid charts, coverage & data quality
    map_integration/# Authorized public/operational shelters, service points & orgs map
  app.dart
  main.dart

backend/
  gemini_ocr/       # Reusable Google Gemini Document Intelligence FastAPI/service module
                    # (official google-genai SDK, PostgreSQL adapter + SQLite test repo)
```

## Roles & Security Model

Supported roles:
- `super_admin` — Super Admin
- `shelter_manager` — Shelter Manager
- `organization_manager` — Organization Manager
- `field_worker` — Field Worker
- `beneficiary` — Beneficiary

### Guardrails
- **Single Auth & Networking Layer**: Smart modules consume Core Flutter's `dioClientProvider.dio` directly—no duplicate token storage or auth interceptors.
- **No AI API Keys in Flutter**: `GEMINI_API_KEY`, `GEMINI_MODEL`, and `GEMINI_TIMEOUT_SECONDS` stay strictly on the backend.
- **Human-in-the-Loop Safety**: AI complaint drafts never invent facts or decide eligibility; OCR records are never auto-imported; duplicate records are never auto-merged; `409` sync conflicts never silently overwrite server data; QR codes carry opaque tokens with zero PII; operational map excludes private addresses.

## Documentation

- [ACCESSBRIDGE_UNIFIED_API_CONTRACT.md](ACCESSBRIDGE_UNIFIED_API_CONTRACT.md) — Unified API contract for OCR, AI Complaints, Duplicates, QR, Offline Sync, Analytics, Map, and Notifications, including main backend dependencies and Render deployment requirements.
- [GEMINI_OCR_DOCUMENTATION.md](GEMINI_OCR_DOCUMENTATION.md) — Google Gemini SDK integration, schemas, duplicate rules, privacy/retention policies, and PostgreSQL/primary-auth unification guide.
- [API_INTEGRATION_CHECKLIST.md](API_INTEGRATION_CHECKLIST.md) — Flutter Core authentication and error-mapping checklist.

## Configuration & Running

```bash
# Flutter dependencies, static analysis & tests
flutter pub get
flutter analyze
flutter test

# Run Android app against backend
flutter run \
  --dart-define=APP_ENV=development \
  --dart-define=API_BASE_URL=http://10.0.2.2:8000/api/v1

# Gemini OCR backend module tests
cd backend/gemini_ocr
.venv/bin/pytest -v
```
