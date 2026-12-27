# AccessBridge Feature–Core Integration Contract

Branch: `feature/flutter-features`  
Aligned with Core branch: `feature/flutter` (`7adfedb`)

## 1. Shared Models & Errors (1-to-1 Alignment)
- `UserRole` (`lib/shared/models/user_role.dart`): `superAdmin`, `shelterManager`, `organizationManager`, `fieldWorker`, `beneficiary` with identical `wireValue` and `dashboardPath` (`/dashboard/<segment>`).
- `UserModel` (`lib/shared/models/user_model.dart`): identical JSON schema and fields.
- `AppConfig`, `AppException` hierarchy, `ErrorMapper`: aligned with `feature/flutter`.

## 2. Plugging Feature Modules into Core Bootstrap (`feature/flutter`)
When merging `feature/flutter-features` with `feature/flutter`, wire the 3 core providers in `ProviderScope` (or `lib/shared/providers/app_providers.dart`):

1. **Shared Dio Client**:
   ```dart
   dioProvider.overrideWith((ref) => ref.watch(dioClientProvider).dio),
   ```
   All 13 features consume `accessBridgeRepositoryProvider`, which executes live REST calls through `dioProvider`.
   Strictly anonymous complaint endpoints pass `Options(extra: {'skipAuth': true})` so `AuthInterceptor` never attaches an `Authorization` header.

2. **Shared Auth Session & Role**:
   ```dart
   currentUserProvider.overrideWith((ref) => ref.watch(authControllerProvider).user),
   currentRoleProvider.overrideWith(
     (ref) => ref.watch(authControllerProvider).role ?? UserRole.beneficiary,
   ),
   ```

3. **Shared GoRouter Routes**:
   Register the feature routes (`/register-beneficiary`, `/needs`, `/needs/new`, `/needs/:id`, `/service-requests`, `/service-requests/new`, `/service-requests/:id`, `/aid-history`, `/complaints`, `/opportunities`, `/notifications`, `/pdf-export`, `/qr/my-code`, `/qr/scan`, `/map`) and swap the placeholder role dashboard widgets in `feature/flutter` with the implemented screens in `lib/features/dashboards/presentation/`.

## 3. Backend REST Endpoints Consumed
All paths are relative to `AppConfig.apiBaseUrl` (`--dart-define=API_BASE_URL=...`):
- `GET /beneficiaries/me/dashboard`, `POST /beneficiaries/register`, `GET /beneficiaries/me/aid-history`
- `GET /needs`, `GET /needs/:id`, `POST /needs` (JSON or multipart `FormData` for attachments)
- `GET /service-requests`, `GET /service-requests/:id`, `POST /service-requests`
- `POST /complaints/anonymous` (`skipAuth: true`), `GET /complaints/track/:ref` (`skipAuth: true`), `GET /admin/complaints/confidential` (Super Admin only)
- `GET /organization/dashboard`, `PATCH /organization/referrals/:id/status`, `POST /needs/:id/claim`, `PATCH /organization/services/:id`, `POST /aid-distributions`
- `GET /shelter-manager/dashboard`, `POST /shelter-manager/duplicates/:id/resolve`, `POST /field-visits`
- `GET /admin/dashboard`, `POST /admin/field-visits/:id/decision`, `PATCH /admin/organizations/:id/status`, `PATCH /admin/users/:id/verify`
- `GET /opportunities`, `POST /opportunities/:id/open-intent`
- `GET /notifications`, `PATCH /notifications/:id/read`, `POST /notifications/read-all`
- `GET /qr/beneficiary-token`, `POST /qr/verify`
- `GET /map/locations` (shelters & authorized facilities only — never beneficiary coordinates), `GET /shelters`

## 4. Production Demo-Fallback Guard
`AppConfig.allowDemoFallback` is **always `false` in `AppEnvironment.production`**. In non-production builds, clearly labeled Demo Mode fallback activates ONLY when backend endpoints are unreachable and renders `DemoModeBanner` on screen.
