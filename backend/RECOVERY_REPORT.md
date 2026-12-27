# Backend recovery report

## Preservation

Recovered the previously untracked backend on `feature/backend-core`. No reset, clean, rebuild, Flutter edit, APK build, deployment or second PostgreSQL database was performed. A pre-edit backend archive excluding the virtual environment and bytecode was saved at `/tmp/accessbridge-backend-before-recovery.tar.gz`. Existing local SQLite data, upload storage and virtual environment remain ignored and untouched by tests.

## Implemented surface

The recovered application registers 72 URL paths across authentication/profile, organizations/shelters/service catalogue, beneficiaries/families/consent, needs, service requests, aid, duplicate checking/review, anonymous/confidential complaints and tracking, AI complaint formatting, referrals, field visits, opportunities, notification inbox/device registration, QR issuance/verification, analytics/dashboards/maps, PDF exports, administration, OCR extraction/review/approval/cancellation/retention and health. Exact methods, aliases and schemas are in `API_DOCUMENTATION.md` and `openapi.json`. All 23 ORM tables remain present.

No requested feature area lacked a router, so no parallel implementation was created. Recovery fixes enforce verified staff access, fail closed for unassigned organizations in sensitive reads/exports/analytics, restrict cross-organization links, validate aid-related resources, serialize aid duplicate checking on the beneficiary row, serialize OCR approval on the job row and scope OCR shelter matching to the job organization. Dashboard aggregate statistics require a staff role.

## Evidence

There was no pre-existing backend test suite. Added isolated regressions for auth login/session envelope and refresh rotation/replay, role authorization, unverified staff, tenant isolation, unassigned scope, aid duplicate guard and record count, complaint tracking privacy and administrator access, Arabic duplicate warnings, missing Gemini credentials and invalid output, deterministic formatter fallback, migration upgrade/downgrade/upgrade, OpenAPI/error envelopes, explicit OCR approval/import-once, PDF binary output, QR tenant scope and module list smoke checks. Final suite: **14 passed, 4 dependency deprecation warnings in 45.26 seconds** using `.venv/bin/pytest -v` from `backend` outside the sandbox. The sandbox TestClient event loop hung before any test could execute. Ruff passed and Python compilation passed.

SQLite migrations successfully create all 23 application tables, roll back and upgrade again in an isolated temporary test file. PostgreSQL offline SQL generation succeeds for revision `0001_initial_schema`. This is compilation evidence only: no live PostgreSQL connection, migration execution or concurrency test was performed. No PostgreSQL connection was supplied in the process environment. Existing application data was not used for testing.

## Outstanding work and readiness

Production readiness is **not established**. Before deployment, validate migrations and model/schema parity against an approved isolated schema on the existing PostgreSQL service; verify aid and OCR concurrency/rollback there. Test real Gemini extraction, timeouts/rate limits and upload retention with consented synthetic documents. Verify actual Flutter Core integration when its client code is available; this checkout contains the Flutter starter only. Exercise all module write workflows and their complete authorization matrix beyond the recovery regressions. Resolve any findings before claiming completion.

Push-device registration and inbox endpoints exist; an external push delivery worker/provider is not implemented. PDF export is a basic text report; multilingual shaping and pagination need product acceptance. Logout revokes refresh tokens while existing access JWTs expire naturally. No password reset/email verification workflow is present. A production super-administrator bootstrap process and dependency pinning still need an operational decision. These are limitations, not undocumented endpoints.

Deployment instructions are preparation only. Do not deploy or create another database without a separate instruction. Credentials, databases, uploads, bytecode, virtual environments and egg metadata are excluded from the commit. The OpenAPI snapshot is an intentional requested artifact.
