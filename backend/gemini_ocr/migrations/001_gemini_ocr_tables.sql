-- AccessBridge Primary PostgreSQL Migration: Gemini AI Document Intelligence Tables
--
-- IMPORTANT:
-- Apply this migration directly to the PRIMARY AccessBridge PostgreSQL database.
-- Do NOT create a second standalone production database or duplicate user tables.
-- `organization_id` and `created_by` / `actor_id` reference the primary backend's
-- existing organizations and users tables.

CREATE TABLE IF NOT EXISTS ocr_jobs (
    job_id TEXT PRIMARY KEY,
    organization_id TEXT NOT NULL,
    created_by TEXT NOT NULL,
    status TEXT NOT NULL,
    document_type TEXT NOT NULL,
    file_name TEXT NOT NULL,
    mime_type TEXT NOT NULL,
    size_bytes INTEGER NOT NULL,
    storage_path TEXT,
    model_used TEXT NOT NULL,
    field_confidence_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    missing_fields_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    ambiguous_fields_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    extraction_warnings_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    source_page INTEGER NOT NULL DEFAULT 1,
    source_row INTEGER,
    consent_confirmed BOOLEAN NOT NULL,
    retention_expires_at TIMESTAMPTZ NOT NULL,
    document_purged BOOLEAN NOT NULL DEFAULT FALSE,
    error_code TEXT,
    error_message TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_ocr_jobs_org_status
    ON ocr_jobs (organization_id, status);

CREATE INDEX IF NOT EXISTS idx_ocr_jobs_retention
    ON ocr_jobs (document_purged, retention_expires_at);

CREATE TABLE IF NOT EXISTS ocr_extracted_records (
    record_id TEXT PRIMARY KEY,
    job_id TEXT NOT NULL REFERENCES ocr_jobs(job_id) ON DELETE CASCADE,
    organization_id TEXT NOT NULL,
    source_page INTEGER NOT NULL DEFAULT 1,
    source_row INTEGER,
    fields_json JSONB NOT NULL,
    field_confidence_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    missing_fields_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    ambiguous_fields_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    extraction_warnings_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    verification_state TEXT NOT NULL,
    verified_fields_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    duplicate_warnings_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    human_notes TEXT,
    imported_target_id TEXT,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_ocr_extracted_records_job
    ON ocr_extracted_records (job_id, source_page, source_row);

CREATE TABLE IF NOT EXISTS ocr_audit_events (
    event_id TEXT PRIMARY KEY,
    job_id TEXT NOT NULL REFERENCES ocr_jobs(job_id) ON DELETE CASCADE,
    organization_id TEXT NOT NULL,
    actor_id TEXT NOT NULL,
    action TEXT NOT NULL,
    metadata_json JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_ocr_audit_events_org
    ON ocr_audit_events (organization_id, created_at DESC);
