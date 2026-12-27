# Environment variables

Configuration is read from process environment by `Settings.from_env()`. `.env` is not automatically loaded by the application; use a process manager or `uvicorn --env-file` with an appropriate dotenv dependency. `.env.example` contains placeholders only.

| Variable | Default / purpose |
| --- | --- |
| APP_NAME | AccessBridge API |
| APP_ENV | development; production enables fail-fast checks |
| PORT | 8000; pass explicitly to uvicorn |
| LOG_LEVEL | INFO |
| DATABASE_URL | Local SQLite development file; required PostgreSQL URL in production |
| JWT_SECRET_KEY | Development placeholder; independent random secret ≥32 characters in production |
| JWT_ALGORITHM | HS256 |
| ACCESS_TOKEN_EXPIRE_MINUTES | 30 |
| REFRESH_TOKEN_EXPIRE_DAYS | 14 |
| QR_SIGNING_SECRET | Development placeholder; independent random secret ≥32 characters in production |
| QR_TOKEN_TTL_MINUTES | 15 |
| CORS_ORIGINS | Comma-separated localhost origins; explicit production origins required |
| GEMINI_API_KEY | Empty; required for OCR, formatter falls back deterministically when empty |
| GEMINI_MODEL | gemini-2.5-flash |
| GEMINI_TIMEOUT_SECONDS | 45 |
| GEMINI_MAX_RETRIES | 2; extraction retries |
| OCR_MAX_FILE_SIZE_BYTES | 15728640 |
| OCR_STORAGE_DIR | ./data/private_uploads; private writable storage |
| OCR_RETENTION_HOURS | 24 |
| OCR_REQUIRE_EXPLICIT_CONSENT | true |
| ALLOW_DEMO_SEED | false; forbidden in production |

`postgres://` and `postgresql://` URLs normalize to SQLAlchemy psycopg URLs. Relative file paths resolve from the server working directory. Keep credentials out of source control and Flutter builds. The ignore rules exclude `.env*` except `.env.example`, virtual environments, local databases, uploads and build metadata.
