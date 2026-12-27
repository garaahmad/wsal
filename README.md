# AccessBridge (Flutter Mobile Application)

AccessBridge is a native Android Flutter application built with a feature-first clean architecture, Material 3 design system, English (LTR) and Arabic (RTL) localization, encrypted session persistence, and role-aware navigation.

## Architecture

```text
lib/
  core/
    config/         # Environment-driven AppConfig (--dart-define=API_BASE_URL)
    constants/      # App constants & REST API endpoints
    errors/         # Typed AppException hierarchy & Dio ErrorMapper
    localization/   # English (LTR) & Arabic (RTL) localization + persisted locale
    network/        # Centralized DioClient, AuthInterceptor (401 refresh), ErrorInterceptor
    routing/        # GoRouter configuration, RouteNames, pure RoleGuard
    security/       # FlutterSecureStorage (Android KeyStore AES-GCM) & TokenManager
    theme/          # Material 3 light/dark palette, typography, and component themes
    widgets/        # Reusable buttons, inputs, cards, dialogs, loading, error & empty states
  features/
    auth/           # Login, registration, logout, session restore, token refresh, validators
    onboarding/     # First-run onboarding carousel with live EN/AR language toggle
    dashboard/      # Adaptive shell + 5 role-specific dashboards + access-denied screen
    profile/        # User profile & Settings (language, theme, security/env status)
    notifications/  # Notification center with read tracking & empty state
  shared/
    models/         # UserRole & UserModel
    providers/      # Riverpod dependency injection & ThemeMode provider
    services/       # SessionEventBus (401 expiry / 403 forbidden signals)
  app.dart
  main.dart
```

## Roles & Security Model

Supported roles:
- `super_admin` — Super Admin
- `shelter_manager` — Shelter Manager
- `organization_manager` — Organization Manager
- `field_worker` — Field Worker
- `beneficiary` — Beneficiary

> **Security Principle:** Frontend route guards (`RoleGuard`) are strictly for user experience and navigation hygiene. Every protected backend API endpoint must independently authenticate the bearer token and enforce RBAC. On session restoration, the app hydrates the authoritative user role from `/auth/me`, and `super_admin` is never selectable during self-registration.

## Configuration

Production URLs are never hardcoded. Configure the API base URL via Dart defines:

```bash
flutter run \
  --dart-define=APP_ENV=staging \
  --dart-define=API_BASE_URL=https://api.staging.example.org/api/v1 \
  --dart-define=SUPPORTS_TOKEN_REFRESH=true
```

In `development` mode, omitting `API_BASE_URL` falls back to `http://10.0.2.2:8000/api/v1` (Android emulator localhost). In `production` mode, `AppConfig.validate()` enforces a non-empty HTTPS `API_BASE_URL`.

## Quality Checks

```bash
flutter analyze
flutter test
```
