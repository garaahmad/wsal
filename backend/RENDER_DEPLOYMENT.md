# Render deployment preparation — not deployed

This is a preparation guide. No Render resource or database was created. Production readiness is blocked pending verification on the existing PostgreSQL database, concurrency testing and live Gemini validation.

For a future approved web service, use repository root directory `backend`, build command `pip install -r requirements.txt`, start command `uvicorn app.main:app --host 0.0.0.0 --port $PORT`, and health endpoint `/health/ready`. This endpoint currently checks connectivity, not migration revision; verify the Alembic revision separately.

Set `APP_ENV=production`, the existing PostgreSQL `DATABASE_URL`, independent random `JWT_SECRET_KEY` and `QR_SIGNING_SECRET` values, explicit `CORS_ORIGINS`, and `ALLOW_DEMO_SEED=false`. Set `GEMINI_API_KEY` through secret environment configuration. Do not create another database. Python 3.11 or newer is required; pin a supported runtime and resolved dependencies before release.

Before any production migration, back up the existing database and validate the initial revision against its actual schema. From `backend`, the migration command is `alembic upgrade head`; the initial migration assumes its tables do not already exist. Never run downgrade on production as a validation step. Use an approved isolated schema on the existing PostgreSQL service for upgrade, inspection and rollback testing. SQLite test results do not establish PostgreSQL correctness.

OCR uploads require private persistent storage mounted at `OCR_STORAGE_DIR`; ephemeral storage can lose documents before approval. Schedule the administrator-only retention purge route or equivalent maintenance only after deployment is separately approved. Do not log uploaded documents, complaint narratives or credentials. Bootstrap a super administrator using an approved operator process; public registration cannot create one and demo seeding is disabled in production.
