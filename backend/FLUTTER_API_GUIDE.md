# Flutter API guide

The current checkout contains only `lib/main.dart`; no Flutter Core API client or endpoint catalogue was found. Compatibility tests verify JSON shapes, not an existing Flutter integration. Flutter files were not modified.

Use a configurable HTTPS base URL, appending `/api/v1` for application endpoints. Send JSON with `Content-Type: application/json`; send `Authorization: Bearer <access_token>` for authenticated calls. Login accepts `email` and `password`. Registration accepts `full_name`, `email`, `password`, `requested_role`, and optional organization/shelter identifiers. Staff accounts remain blocked until administrator verification.

Login/registration return `user`, `access_token`, `refresh_token`, `token_type`, `expires_in`, `expires_at`. `/auth/me` wraps the user in `user`; `/profile` returns the user directly. Store tokens in platform secure storage. Refresh using `/auth/refresh` and replace both tokens atomically; refresh tokens rotate. Logout revokes refresh tokens; existing access tokens expire naturally.

Lists use `items`, `total`, `limit`, `offset` where documented in OpenAPI. Timestamps are ISO 8601. Handle `code`, `message`, `detail`, optional `errors` on failure. Treat 401 as expired/invalid authentication, 403 as denied/unverified, 409 as a workflow conflict, and 422 as invalid input.

OCR uses multipart POST `/ocr/extract`: `document` file, `consent_confirmed` boolean, optional `document_hint`. Review extracted records, PATCH corrections, then explicitly POST `human_approved: true` to the job approval route. Display duplicate warnings and request explicit acknowledgment. Never send Gemini credentials from Flutter. AI formatter output always requires human review.

Anonymous complaints require no token. Keep the returned tracking reference private. PDF routes return binary `application/pdf`, not JSON. QR payloads are signed tokens, verified through the QR API. Use `openapi.json` for exact route schemas, enum values and response types; aliases are listed in `API_DOCUMENTATION.md`.
