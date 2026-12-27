"""Regenerate the checked-in API contract from registered routes."""
import json
from pathlib import Path

from app.main import app

root = Path(__file__).parent
schema = app.openapi()
(root / 'openapi.json').write_text(json.dumps(schema, indent=2, ensure_ascii=False) + '\n')
lines = ['# AccessBridge API', '', 'Generated from registered FastAPI routes. See `openapi.json` for exact request, response, enum and validation schemas.', '',
'Authentication uses `Authorization: Bearer <access_token>`. Staff accounts require administrator verification. Organization-owned resources are scoped to the authenticated organization; super administrators have global access.', '',
'Lists generally use `limit` (1–200) and `offset`, returning `items`, `total`, `limit`, `offset`. Errors return `code`, `message`, `detail` and optional field `errors`.', '',
'| Method | Path | Operation |', '| --- | --- | --- |']
for path, operations in schema['paths'].items():
    for method, operation in operations.items():
        lines.append(f"| {method.upper()} | `{path}` | {operation.get('summary', '')} |")
lines += ['', '## Verification limits', '', 'Route registration does not establish end-to-end correctness. Isolated tests cover selected workflows. PostgreSQL migration execution, concurrency and live Gemini integration remain unverified.']
(root / 'API_DOCUMENTATION.md').write_text('\n'.join(lines)+'\n')
