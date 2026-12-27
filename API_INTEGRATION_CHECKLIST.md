# AccessBridge Flutter Core — API Integration Checklist

> **Integration Status:** **NOT YET INTEGRATED WITH BACKEND**  
> As of this verification (`feature/flutter`), no backend branch or API contract files (`openapi.json`, `API_DOCUMENTATION.md`, `FLUTTER_API_GUIDE.md`, `ERROR_CODES.md`) are present in `https://github.com/garaahmad/wsal.git` or in this local workspace.  
>
> All endpoint paths and payload keys currently configured in Flutter Core are **client-side contract placeholders** that must be verified against the real backend OpenAPI specification before enabling live integration.

---

## 1. Prerequisites Before Integration Begins

- [ ] Backend branch (`feature/backend-core` or `main`) pushed to `https://github.com/garaahmad/wsal.git` with authoritative `openapi.json`, `API_DOCUMENTATION.md`, and `ERROR_CODES.md`.
- [ ] Staging / development `API_BASE_URL` confirmed (passed via `--dart-define=API_BASE_URL=...`; never hardcoded in source control).
- [ ] Exact API base prefix confirmed (e.g., `/api/v1` vs `/api` vs root) and verified against `AppConfig.fromEnvironment()` in `lib/core/config/app_config.dart`.
- [ ] Confirm whether backend supports access-token refresh (`--dart-define=SUPPORTS_TOKEN_REFRESH=true|false`).
- [ ] Confirm HTTPS TLS configuration for staging/production (`AppConfig.validate()` rejects non-HTTPS production URLs).

---

## 2. Authentication Endpoint Path Verification

Current paths defined in `lib/core/constants/api_endpoints.dart` (to be verified against backend `openapi.json`):

| Capability | Current Flutter Path & Method | Auth Header Sent | Verify Against Backend |
| :--- | :--- | :--- | :--- |
| Login | `POST /auth/login` | No (`skipAuth: true`) | [ ] Exact path & HTTP method |
| Register | `POST /auth/register` | No (`skipAuth: true`) | [ ] Exact path & HTTP method |
| Logout | `POST /auth/logout` | Yes (Bearer) | [ ] Exact path, method (`POST` vs `DELETE`), and whether `refresh_token` body is expected |
| Refresh Token | `POST /auth/refresh` | No (`skipAuth: true`) | [ ] Exact path, method, and token transport (body vs header vs cookie) |
| Current User | `GET /auth/me` | Yes (Bearer) | [ ] Exact path & HTTP method |

> **Note on Non-Auth Paths:** `ApiEndpoints.profile`, `ApiEndpoints.notifications`, and `ApiEndpoints.dashboardSummary` are currently unintegrated placeholders. Do not treat them as live endpoints until backend contracts are published.

---

## 3. Login Schema Verification

### Current Flutter Request (`lib/features/auth/data/models/auth_requests.dart`)
```json
{
  "email": "user@example.org",
  "password": "<user-input>"
}
```
- [ ] Confirm login identifier field name (`email` vs `username` / `identifier` / `phone`).
- [ ] Confirm whether backend requires additional fields (e.g., `device_name`, `platform`).
- [ ] Confirm email normalization behavior (Flutter trims and lowercases `email`).

### Current Flutter Response Parsing (`auth_session.dart` & `auth_tokens.dart`)
- Unwraps either top-level JSON or `{ "data": { ... } }`.
- Requires a `"user"` object in the login response.
- Extracts tokens from top-level, `"tokens"`, or `"data"` using:
  - Access token: `access_token` | `accessToken` | `token`
  - Refresh token (optional): `refresh_token` | `refreshToken`
  - Token type (default `"Bearer"`): `token_type` | `tokenType`
  - Expiry (optional): `expires_at` / `expiresAt` (ISO-8601 or Unix seconds/ms) or `expires_in` / `expiresIn` (seconds)

### Potential Mismatches to Check
- [ ] **Missing `user` object on login:** If the backend returns only tokens on login (e.g. OAuth2 password grant) and expects a subsequent `GET /auth/me`, `AuthSession.fromJson` will currently throw `FormatException` and must be updated to chain `fetchCurrentUser()`.
- [ ] **Custom response envelope:** If backend wraps payloads in keys other than `data` (e.g., `result` or `payload`), update `AuthSession.fromJson` and `AuthTokens.fromJson`.

---

## 4. Registration Schema Verification

### Current Flutter Request (`lib/features/auth/data/models/auth_requests.dart`)
```json
{
  "full_name": "Trimmed Full Name",
  "email": "user@example.org",
  "password": "<user-input>",
  "requested_role": "beneficiary",
  "phone": "+970 59 000 0000"
}
```
*(Note: `phone` is omitted when blank; `super_admin` is never submitted from the client and falls back to `beneficiary`.)*

### Potential Mismatches to Check
- [ ] **Field naming:** Verify `full_name` vs `name` / `first_name`+`last_name`, `phone` vs `phone_number`, `requested_role` vs `role`, and whether `password_confirmation` is required by the backend.
- [ ] **Self-registration role rules:** Confirm which roles (`beneficiary`, `field_worker`, `organization_manager`, `shelter_manager`) are accepted on public registration vs invitation-only / admin-provisioned.
- [ ] **Post-registration response:** Flutter currently expects an immediate `AuthSession` (`user` + `tokens`). If the backend returns `201 Created` *without* tokens (e.g., email verification or manual approval required), add a pending-verification UI state instead of auto-authenticating.
- [ ] **Password policy alignment:** Flutter validates min 8 characters with uppercase, lowercase, and digit (`lib/features/auth/presentation/utils/auth_validators.dart`). Align with backend password policy (e.g., special characters, max length).

---

## 5. `/auth/me`, User Model & Role Mapping Verification

### Current Flutter `UserModel.fromJson` (`lib/shared/models/user_model.dart`)
- Required keys: `id` (`user_id` / `_id`), `email`, `role` (string or `{ "name" | "slug": "..." }`).
- Optional keys: `full_name` (`fullName` / `name`), `phone` (`phone_number`), `organization_name` (`organizationName`), `shelter_name` (`shelterName`), `avatar_url` (`avatarUrl`), `is_verified` (`isVerified`), `created_at` (`createdAt`).

### Current Flutter `UserRole.tryParse` (`lib/shared/models/user_role.dart`)
Normalized (case/hyphen/space/camelCase-insensitive) accepted values:
- `super_admin` (`superadmin`, `admin`) -> `UserRole.superAdmin`
- `shelter_manager` (`sheltermanager`) -> `UserRole.shelterManager`
- `organization_manager` (`organizationmanager`, `org_manager`) -> `UserRole.organizationManager`
- `field_worker` (`fieldworker`) -> `UserRole.fieldWorker`
- `beneficiary` -> `UserRole.beneficiary`

### Potential Mismatches to Check
- [ ] **Exact role enum values:** Confirm backend role strings match the 5 AccessBridge roles above (and verify whether backend uses single `role` vs array `roles: [...]`).
- [ ] **Nested relations:** If backend returns nested objects such as `organization: { "id": "...", "name": "..." }` or `shelter: { "id": "...", "name": "..." }` instead of flat `organization_name` / `shelter_name`, extend `UserModel.fromJson` accordingly.
- [ ] **Authoritative role refresh:** `AuthRepositoryImpl.restoreSession()` already calls `GET /auth/me` on app startup to overwrite stale cached roles. Verify `/auth/me` response shape matches (`{ "user": {...} }`, `{ "data": {...} }`, or root user object).
- [ ] **Offline restoration policy:** When `/auth/me` fails with `NetworkException` and the stored token is not expired, Flutter restores the cached session locally while still letting the backend enforce authorization on subsequent API calls. Confirm this matches security expectations.

---

## 6. Token Refresh & Session Expiration Verification

Implemented in `lib/core/network/auth_interceptor.dart`, `lib/core/network/dio_client.dart`, and `lib/features/auth/data/repositories/auth_repository_impl.dart`:

- Uses `QueuedInterceptor` with a single-flight lock (`_inFlightRefresh`) and dedicated auxiliary `Dio` instance to prevent deadlocks or duplicate concurrent refreshes.
- Injects `Authorization: <tokenType> <accessToken>` on authenticated requests.
- On `401 Unauthorized` (when `supportsTokenRefresh == true` and request is not marked `skipAuth`/`skipAuthRefresh`):
  1. Checks if a sibling request already refreshed the token.
  2. Sends `POST /auth/refresh` with `{ "refresh_token": "<token>" }`.
  3. Persists returned `AuthTokens` (retaining existing `refresh_token` if backend does not rotate it).
  4. Retries the original request once (`skipAuthRefresh: true`).
  5. On failure, clears encrypted storage (`TokenManager.clearSession()`) and emits `SessionExpiredEvent`, transitioning `AuthController` to unauthenticated and redirecting to `/auth/login`.

### Potential Mismatches to Check
- [ ] Confirm whether backend supports refresh tokens at all (if not, set `--dart-define=SUPPORTS_TOKEN_REFRESH=false`).
- [ ] Confirm refresh token transport: JSON body (`refresh_token`) vs `Authorization` header vs `HttpOnly` cookie.
- [ ] Confirm refresh token rotation & revocation status codes (`401` vs `403` when refresh token is revoked/reused).
- [ ] Confirm access token expiration semantics and whether JWT `exp` claim parsing is needed if backend omits `expires_in` / `expires_at`.

---

## 7. Error Handling & Response Consistency Verification

Implemented in `lib/core/errors/error_mapper.dart` and `lib/core/network/error_interceptor.dart`:

- Maps `400/422` -> `ValidationException`, `401` -> `UnauthorizedException`, `403` -> `ForbiddenException` (+ `AccessForbiddenEvent`), `404` -> `NotFoundException`, `409` -> `ConflictException`, `429` -> `RateLimitException`, `5xx` -> `ServerException`, timeouts/connectivity -> `NetworkException`.

### Potential Mismatches to Check
- [ ] **FastAPI / Pydantic 422 format:** If backend returns `detail` as an array of `{ loc, msg, type }` objects, update `ErrorMapper._extractMessage` and `_extractFieldErrors` (currently expects string `message`/`detail` and map `errors`).
- [ ] **NestJS / class-validator format:** If backend returns `message` as a `List<String>`, update `ErrorMapper._extractMessage` to join/format list messages cleanly.
- [ ] **Localized backend error codes:** Map backend `error_code` / `code` values into `AppLocalizations` (EN/AR) once `ERROR_CODES.md` is finalized.

---

## 8. Post-Contract Integration Verification Plan

Once backend `openapi.json` and staging URL are available:
- [ ] Reconcile every checklist item above and update models/datasources/mappers for any mismatches.
- [ ] Add live/contract integration tests against the staging API for login, registration, `/auth/me`, 401 token refresh, logout, and 403 RBAC enforcement across all 5 roles.
- [ ] Wire role dashboards, notifications, and profile endpoints to real backend APIs (removing current shell placeholder counters).
- [ ] Re-run `flutter analyze`, `flutter test`, and Android APK build before merging to `main`.
