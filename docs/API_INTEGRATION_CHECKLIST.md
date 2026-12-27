# AccessBridge — Phase 1 Feature Audit & Phase 3 Backend API Integration Checklist

Branch: `feature/flutter-features` (integrated with Agent 1 Core `feature/flutter` @ `7adfedb`)  
Repository: `https://github.com/garaahmad/wsal.git`

## 1. Core Integration Verification (Phase 2)

| Core Subsystem | Agent 1 Core Source | Feature Integration Status |
|---|---|---|
| HTTP Client | `lib/core/network/dio_client.dart` (`dioClientProvider`) | Integrated — `AccessBridgeRepository` consumes `ref.watch(dioClientProvider).dio` directly |
| Authentication & Roles | `lib/features/auth/presentation/providers/auth_controller.dart` (`authControllerProvider`) | Integrated — Login, Register, Splash, Session Restore, Refresh, Logout, and Role RBAC preserved untouched |
| Navigation & Guards | `lib/core/routing/app_router.dart`, `role_guard.dart`, `route_names.dart` | Integrated — All 13 feature routes registered cleanly; `RoleGuard` blocks cross-role dashboards & restricts `/qr/scan` to authorized staff |
| Localization (EN LTR / AR RTL) | `lib/core/localization/app_localizations.dart`, `locale_provider.dart` | Integrated — `FeatureStrings` delegates directly to Core's active `Locale` |
| Material 3 Design System | `lib/core/theme/app_theme.dart`, `lib/core/widgets/widgets.dart` | Integrated — Reuses `AppTheme`, `AppLoading`, `AppErrorState`, `AppEmptyState`, `AppCard`, `RoleBadge` |

## 2. Functional Feature Audit (Phase 1)

| # | Feature | Audit Findings & Fixes Applied | Live Backend Status |
|---|---|---|---|
| 1 | Beneficiary Dashboard | Displays profile, unique copyable beneficiary ref#, needs, open requests, aid history, unread notifications, QR & PDF shortcuts. Integrated under Core `Key('beneficiary_dashboard')`. | Client implemented; awaiting live backend deployment |
| 2 | Beneficiary Registration | Family info, dynamic household members CRUD, shelter dropdown, optional contact toggle, needs chips, granular consent. **Fixed**: extracted `_AddHouseholdMemberDialog` StatefulWidget to eliminate `TextEditingController` disposal-during-pop-animation crash. | Client implemented; awaiting live backend deployment |
| 3 | Needs Management | List + category/status filters, create need with category/urgency/description + `file_picker` v13 attachments (multipart upload when local files exist), detail screen with status timeline. | Client implemented; awaiting live backend deployment |
| 4 | Service Requests | Supports all 6 required categories (Healthcare, Education, Legal Assistance, Psychological Support, Accessibility Services, Other Humanitarian Services), create + filter + detail timeline. | Client implemented; awaiting live backend deployment |
| 5 | Confidential Complaints | Strictly anonymous submission (`AuthInterceptor.skipAuthKey: true`), private tracking reference, identity-free status lookup. **RBAC Verified**: Oversight tab hidden & repository throws `ForbiddenException` for all non-`superAdmin` roles. | Client implemented; awaiting live backend deployment |
| 6 | Organization Dashboard | Org profile, incoming referrals with live status progression, uncovered needs claim, available services toggle, aid distribution logger, coverage stats. **Fixed**: extracted `_RecordAidDistributionDialog` StatefulWidget. | Client implemented; awaiting live backend deployment |
| 7 | Shelter Manager Dashboard | Shelter capacity & utilities, KPI cards, family search, urgent cases, duplicate review (`Confirm & Merge` / `Not Duplicate`), field visits, aid log. **Fixed**: extracted `_RequestFieldVisitDialog` StatefulWidget. | Client implemented; awaiting live backend deployment |
| 8 | Super Admin Dashboard | Global KPIs, field visit approvals (Approve/Reject), coverage gaps, organizations approval/suspension, shelters, users verification toggle, audit log, authorized confidential complaints link. | Client implemented; awaiting live backend deployment |
| 9 | Opportunities | Lists opportunities, registration shortcut, external URL launch (`url_launcher`), truthful tracking (`externalLinkOpened` unconfirmed vs backend-confirmed statuses — never falsely claims submitted). | Client implemented; awaiting live backend deployment |
| 10 | Notifications | Integrated into Core `DashboardShell` + `NotificationsScreen`, unread filter, mark-read/mark-all-read, deep links to `/service-requests/:id`, `/needs/:id`, `/aid-history`, `/opportunities`. | Client implemented; awaiting live backend deployment |
| 11 | PDF Export | Generates real `%PDF-` documents for Beneficiary Report, Aid History, and Request Summary in both **Arabic (RTL)** and **English (LTR)** using bundled `NotoSansArabic` and `DejaVuSans` fonts + `printing` preview/share. | Fully working offline & verified by binary PDF tests |
| 12 | QR Features | Beneficiary QR display (`qr_flutter`) with expiry countdown & refresh; camera QR scanner (`mobile_scanner`) + manual token fallback; backend verification handling `valid`, `expired`, `invalid`, `revoked`. | Client + contract verified; awaiting live backend verification |
| 13 | Privacy-Safe Map | OpenStreetMap (`flutter_map`) showing shelters & authorized service centers only, category filters, accessible list mode, detail sheet. **Fixed**: wrapped detail bottom sheet in `SafeArea` + `SingleChildScrollView` to eliminate 26px overflow. Strictly filters out non-authorized/beneficiary coordinates. | Client implemented; awaiting live backend deployment |

## 3. Backend API Endpoint Checklist (Phase 3)

> **Honesty & Production Safety Note:** No backend API OpenAPI spec or running production backend server exists in this workspace (`https://github.com/garaahmad/wsal.git` contains only the Flutter client). Therefore, **no live production backend integration is claimed**. Every endpoint below is wired via Agent 1's shared `DioClient` and verified against mocked Dio HTTP contract tests. In `AppEnvironment.production`, `allowIntegrationAdapterFallbackProvider` is strictly `false` — production builds never fabricate or fall back to sample data.

| Priority | Feature | Method & Endpoint | Auth Header | Missing Backend Handling |
|---|---|---|---|---|
| 1 | Beneficiary Registration | `POST /beneficiaries/register`, `GET /shelters` | Bearer JWT | Preview adapter in non-prod only (banner shows endpoint) |
| 2 | Login & Profile | `POST /auth/login`, `POST /auth/register`, `POST /auth/refresh`, `GET /auth/me`, `POST /auth/logout` | Public / Bearer JWT | Handled by Agent 1 Core `AuthRepositoryImpl` (no mock fallback) |
| 3 | Needs Registration | `GET /needs`, `GET /needs/:id`, `POST /needs` (JSON or multipart), `POST /needs/:id/claim` | Bearer JWT | Preview adapter in non-prod only |
| 4 | Service Requests | `GET /service-requests`, `GET /service-requests/:id`, `POST /service-requests` | Bearer JWT | Preview adapter in non-prod only |
| 5 | Aid History & Distribution | `GET /beneficiaries/me/aid-history`, `POST /aid-distributions` | Bearer JWT | Preview adapter in non-prod only |
| 6 | Confidential Complaints | `POST /complaints/anonymous`, `GET /complaints/track/:ref`, `GET /admin/complaints/confidential` | **Omitted (`skipAuth: true`)** for submit/track; Super Admin JWT for oversight | Preview adapter in non-prod only |
| 7 | Notifications | `GET /notifications`, `PATCH /notifications/:id/read`, `POST /notifications/read-all` | Bearer JWT | Preview adapter in non-prod only |
| 8 | Dashboard Statistics | `GET /beneficiaries/me/dashboard`, `GET /organization/dashboard`, `GET /shelter-manager/dashboard`, `GET /admin/dashboard` | Bearer JWT | Preview adapter in non-prod only |
| 9 | Referrals / Duplicates / Visits / Admin | `PATCH /organization/referrals/:id/status`, `PATCH /organization/services/:id`, `POST /shelter-manager/duplicates/:id/resolve`, `POST /field-visits`, `POST /admin/field-visits/:id/decision`, `PATCH /admin/organizations/:id/status`, `PATCH /admin/users/:id/verify` | Bearer JWT | Preview adapter in non-prod only |
| 10 | Opportunities | `GET /opportunities`, `POST /opportunities/:id/open-intent` | Bearer JWT | Preview adapter in non-prod only |
| 11 | QR Verification | `GET /qr/beneficiary-token`, `POST /qr/verify` | Bearer JWT | Preview adapter in non-prod only |
| 12 | Service Map | `GET /map/locations` (`is_authorized_facility == true` enforced) | Bearer JWT | Preview adapter in non-prod only |
