"""Initial AccessBridge PostgreSQL schema covering all core, operational,
support, audit, QR, and Gemini OCR tables.

Revision ID: 0001_initial_schema
Revises:
Create Date: 2026-12-27 14:30:00
"""

from __future__ import annotations

from typing import Sequence, Union

import sqlalchemy as sa

from alembic import op

revision: str = "0001_initial_schema"
down_revision: Union[str, Sequence[str], None] = None
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        "organizations",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("code", sa.String(64), nullable=False, unique=True),
        sa.Column("name", sa.String(200), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("contact_email", sa.String(255), nullable=True),
        sa.Column("contact_phone", sa.String(40), nullable=True),
        sa.Column("region", sa.String(120), nullable=True),
        sa.Column("status", sa.String(32), nullable=False, server_default="active"),
        sa.Column("is_demo", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_organizations_code", "organizations", ["code"], unique=True)
    op.create_index("ix_organizations_region", "organizations", ["region"])
    op.create_index("ix_organizations_status", "organizations", ["status"])

    op.create_table(
        "shelters",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("code", sa.String(64), nullable=False, unique=True),
        sa.Column("name", sa.String(200), nullable=False),
        sa.Column("region", sa.String(120), nullable=False),
        sa.Column("address", sa.String(300), nullable=True),
        sa.Column("latitude", sa.Float(), nullable=True),
        sa.Column("longitude", sa.Float(), nullable=True),
        sa.Column("capacity_families", sa.Integer(), nullable=False, server_default="100"),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("manager_user_id", sa.String(64), nullable=True),
        sa.Column("contact_phone", sa.String(40), nullable=True),
        sa.Column("utilities", sa.JSON(), nullable=False),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("is_demo", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_shelters_code", "shelters", ["code"], unique=True)
    op.create_index("ix_shelters_region", "shelters", ["region"])
    op.create_index("ix_shelters_organization_id", "shelters", ["organization_id"])
    op.create_index("ix_shelters_manager_user_id", "shelters", ["manager_user_id"])
    op.create_index("ix_shelters_region_active", "shelters", ["region", "is_active"])

    op.create_table(
        "users",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("full_name", sa.String(200), nullable=False),
        sa.Column("email", sa.String(255), nullable=False, unique=True),
        sa.Column("password_hash", sa.String(255), nullable=False),
        sa.Column("role", sa.String(32), nullable=False, server_default="beneficiary"),
        sa.Column("phone", sa.String(40), nullable=True),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "shelter_id",
            sa.String(64),
            sa.ForeignKey("shelters.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("avatar_url", sa.String(500), nullable=True),
        sa.Column("is_verified", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("is_demo", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_users_email", "users", ["email"], unique=True)
    op.create_index("ix_users_role", "users", ["role"])
    op.create_index("ix_users_organization_id", "users", ["organization_id"])
    op.create_index("ix_users_shelter_id", "users", ["shelter_id"])
    op.create_index("ix_users_org_role", "users", ["organization_id", "role"])

    # Add deferred FK from shelters.manager_user_id -> users.id on PostgreSQL
    bind = op.get_bind()
    if bind.dialect.name != "sqlite":
        op.create_foreign_key(
            "fk_shelters_manager_user",
            "shelters",
            "users",
            ["manager_user_id"],
            ["id"],
            ondelete="SET NULL",
        )

    op.create_table(
        "refresh_tokens",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column(
            "user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("jti", sa.String(64), nullable=False, unique=True),
        sa.Column("token_hash", sa.String(128), nullable=False, unique=True),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("replaced_by_jti", sa.String(64), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_refresh_tokens_user_id", "refresh_tokens", ["user_id"])
    op.create_index("ix_refresh_tokens_jti", "refresh_tokens", ["jti"], unique=True)
    op.create_index("ix_refresh_tokens_token_hash", "refresh_tokens", ["token_hash"], unique=True)
    op.create_index("ix_refresh_tokens_expires_at", "refresh_tokens", ["expires_at"])

    op.create_table(
        "beneficiaries",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("reference_code", sa.String(64), nullable=False, unique=True),
        sa.Column(
            "user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "shelter_id",
            sa.String(64),
            sa.ForeignKey("shelters.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("full_name", sa.String(200), nullable=False),
        sa.Column("normalized_name", sa.String(200), nullable=False),
        sa.Column("phone_number", sa.String(40), nullable=True),
        sa.Column("alternative_contact", sa.String(120), nullable=True),
        sa.Column("national_id_hash", sa.String(128), nullable=True),
        sa.Column("is_verified", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("source_ocr_job_id", sa.String(64), nullable=True),
        sa.Column("source_ocr_record_id", sa.String(64), nullable=True),
        sa.Column("is_demo", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column(
            "created_by_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_beneficiaries_reference_code", "beneficiaries", ["reference_code"], unique=True)
    op.create_index("ix_beneficiaries_user_id", "beneficiaries", ["user_id"])
    op.create_index("ix_beneficiaries_organization_id", "beneficiaries", ["organization_id"])
    op.create_index("ix_beneficiaries_shelter_id", "beneficiaries", ["shelter_id"])
    op.create_index("ix_beneficiaries_full_name", "beneficiaries", ["full_name"])
    op.create_index("ix_beneficiaries_normalized_name", "beneficiaries", ["normalized_name"])
    op.create_index("ix_beneficiaries_phone_number", "beneficiaries", ["phone_number"])
    op.create_index("ix_beneficiaries_national_id_hash", "beneficiaries", ["national_id_hash"])
    op.create_index("ix_beneficiaries_source_ocr_job_id", "beneficiaries", ["source_ocr_job_id"])
    op.create_index("ix_beneficiaries_org_name", "beneficiaries", ["organization_id", "normalized_name"])
    op.create_index("ix_beneficiaries_shelter_org", "beneficiaries", ["shelter_id", "organization_id"])

    op.create_table(
        "families",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("reference_code", sa.String(64), nullable=False, unique=True),
        sa.Column(
            "beneficiary_id",
            sa.String(64),
            sa.ForeignKey("beneficiaries.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "shelter_id",
            sa.String(64),
            sa.ForeignKey("shelters.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("family_name", sa.String(200), nullable=False),
        sa.Column("head_of_household_name", sa.String(200), nullable=False),
        sa.Column("household_size", sa.Integer(), nullable=False, server_default="1"),
        sa.Column("special_notes", sa.Text(), nullable=True),
        sa.Column("is_demo", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_families_reference_code", "families", ["reference_code"], unique=True)
    op.create_index("ix_families_beneficiary_id", "families", ["beneficiary_id"])
    op.create_index("ix_families_organization_id", "families", ["organization_id"])
    op.create_index("ix_families_shelter_id", "families", ["shelter_id"])
    op.create_index("ix_families_org_shelter", "families", ["organization_id", "shelter_id"])

    op.create_table(
        "family_members",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column(
            "family_id",
            sa.String(64),
            sa.ForeignKey("families.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("full_name", sa.String(200), nullable=False),
        sa.Column("relationship_to_head", sa.String(80), nullable=False, server_default="member"),
        sa.Column("age", sa.Integer(), nullable=True),
        sa.Column("gender", sa.String(32), nullable=True),
        sa.Column("has_disability", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("medical_notes", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_family_members_family_id", "family_members", ["family_id"])

    op.create_table(
        "consent_records",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column(
            "beneficiary_id",
            sa.String(64),
            sa.ForeignKey("beneficiaries.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("purpose", sa.String(64), nullable=False),
        sa.Column("granted", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("consent_version", sa.String(32), nullable=False, server_default="1.0"),
        sa.Column(
            "captured_by_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("metadata_json", sa.JSON(), nullable=False),
        sa.Column("captured_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_consent_records_beneficiary_id", "consent_records", ["beneficiary_id"])
    op.create_index("ix_consent_records_user_id", "consent_records", ["user_id"])
    op.create_index("ix_consent_records_organization_id", "consent_records", ["organization_id"])
    op.create_index("ix_consent_records_purpose", "consent_records", ["purpose"])
    op.create_index(
        "ix_consent_beneficiary_purpose", "consent_records", ["beneficiary_id", "purpose"]
    )

    op.create_table(
        "needs",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("reference_code", sa.String(64), nullable=False, unique=True),
        sa.Column(
            "beneficiary_id",
            sa.String(64),
            sa.ForeignKey("beneficiaries.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "shelter_id",
            sa.String(64),
            sa.ForeignKey("shelters.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "claimed_by_organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("category", sa.String(40), nullable=False),
        sa.Column("urgency", sa.String(24), nullable=False, server_default="medium"),
        sa.Column("description", sa.Text(), nullable=False),
        sa.Column("attachments", sa.JSON(), nullable=False),
        sa.Column("status", sa.String(32), nullable=False, server_default="submitted"),
        sa.Column(
            "created_by_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("is_demo", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_needs_reference_code", "needs", ["reference_code"], unique=True)
    op.create_index("ix_needs_beneficiary_id", "needs", ["beneficiary_id"])
    op.create_index("ix_needs_organization_id", "needs", ["organization_id"])
    op.create_index("ix_needs_shelter_id", "needs", ["shelter_id"])
    op.create_index("ix_needs_claimed_by_organization_id", "needs", ["claimed_by_organization_id"])
    op.create_index("ix_needs_category", "needs", ["category"])
    op.create_index("ix_needs_urgency", "needs", ["urgency"])
    op.create_index("ix_needs_status", "needs", ["status"])
    op.create_index("ix_needs_org_status_category", "needs", ["organization_id", "status", "category"])

    op.create_table(
        "services",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "shelter_id",
            sa.String(64),
            sa.ForeignKey("shelters.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("name", sa.String(200), nullable=False),
        sa.Column("category", sa.String(40), nullable=False),
        sa.Column("description", sa.Text(), nullable=True),
        sa.Column("eligibility_notes", sa.Text(), nullable=True),
        sa.Column("contact_phone", sa.String(40), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("is_demo", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_services_organization_id", "services", ["organization_id"])
    op.create_index("ix_services_shelter_id", "services", ["shelter_id"])
    op.create_index("ix_services_category", "services", ["category"])
    op.create_index("ix_services_org_active", "services", ["organization_id", "is_active"])

    op.create_table(
        "service_requests",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("reference_code", sa.String(64), nullable=False, unique=True),
        sa.Column(
            "beneficiary_id",
            sa.String(64),
            sa.ForeignKey("beneficiaries.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "shelter_id",
            sa.String(64),
            sa.ForeignKey("shelters.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "service_id",
            sa.String(64),
            sa.ForeignKey("services.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("category", sa.String(40), nullable=False),
        sa.Column("urgency", sa.String(24), nullable=False, server_default="medium"),
        sa.Column("title", sa.String(200), nullable=False),
        sa.Column("description", sa.Text(), nullable=False),
        sa.Column("is_confidential", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("status", sa.String(32), nullable=False, server_default="submitted"),
        sa.Column(
            "assigned_to_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "created_by_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("resolution_notes", sa.Text(), nullable=True),
        sa.Column("is_demo", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_service_requests_reference_code", "service_requests", ["reference_code"], unique=True)
    op.create_index("ix_service_requests_beneficiary_id", "service_requests", ["beneficiary_id"])
    op.create_index("ix_service_requests_organization_id", "service_requests", ["organization_id"])
    op.create_index("ix_service_requests_shelter_id", "service_requests", ["shelter_id"])
    op.create_index("ix_service_requests_service_id", "service_requests", ["service_id"])
    op.create_index("ix_service_requests_category", "service_requests", ["category"])
    op.create_index("ix_service_requests_status", "service_requests", ["status"])
    op.create_index("ix_service_requests_assigned_to_user_id", "service_requests", ["assigned_to_user_id"])
    op.create_index("ix_service_requests_org_status", "service_requests", ["organization_id", "status"])
    op.create_index(
        "ix_service_requests_category_conf", "service_requests", ["category", "is_confidential"]
    )

    op.create_table(
        "aid_records",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("reference_code", sa.String(64), nullable=False, unique=True),
        sa.Column(
            "beneficiary_id",
            sa.String(64),
            sa.ForeignKey("beneficiaries.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "shelter_id",
            sa.String(64),
            sa.ForeignKey("shelters.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "need_id",
            sa.String(64),
            sa.ForeignKey("needs.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "service_request_id",
            sa.String(64),
            sa.ForeignKey("service_requests.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("aid_category", sa.String(64), nullable=False),
        sa.Column("quantity", sa.Integer(), nullable=False, server_default="1"),
        sa.Column("unit", sa.String(40), nullable=False, server_default="package"),
        sa.Column("delivery_date", sa.Date(), nullable=False),
        sa.Column("notes", sa.Text(), nullable=True),
        sa.Column(
            "delivered_by_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "duplicate_override_acknowledged",
            sa.Boolean(),
            nullable=False,
            server_default=sa.false(),
        ),
        sa.Column("source_ocr_job_id", sa.String(64), nullable=True),
        sa.Column("source_ocr_record_id", sa.String(64), nullable=True),
        sa.Column("is_demo", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_aid_records_reference_code", "aid_records", ["reference_code"], unique=True)
    op.create_index("ix_aid_records_beneficiary_id", "aid_records", ["beneficiary_id"])
    op.create_index("ix_aid_records_organization_id", "aid_records", ["organization_id"])
    op.create_index("ix_aid_records_shelter_id", "aid_records", ["shelter_id"])
    op.create_index("ix_aid_records_aid_category", "aid_records", ["aid_category"])
    op.create_index("ix_aid_records_delivery_date", "aid_records", ["delivery_date"])
    op.create_index("ix_aid_records_source_ocr_job_id", "aid_records", ["source_ocr_job_id"])
    op.create_index(
        "ix_aid_records_ben_cat_date",
        "aid_records",
        ["beneficiary_id", "aid_category", "delivery_date"],
    )
    op.create_index("ix_aid_records_org_date", "aid_records", ["organization_id", "delivery_date"])

    op.create_table(
        "duplicate_warnings",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("entity_type", sa.String(32), nullable=False),
        sa.Column("source_entity_id", sa.String(64), nullable=False),
        sa.Column("matched_entity_id", sa.String(64), nullable=False),
        sa.Column("reason", sa.String(64), nullable=False),
        sa.Column("matched_fields", sa.JSON(), nullable=False),
        sa.Column("match_score", sa.Float(), nullable=False, server_default="0"),
        sa.Column("summary", sa.Text(), nullable=False),
        sa.Column("status", sa.String(32), nullable=False, server_default="open"),
        sa.Column(
            "reviewed_by_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("review_notes", sa.Text(), nullable=True),
        sa.Column("reviewed_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_duplicate_warnings_organization_id", "duplicate_warnings", ["organization_id"])
    op.create_index("ix_duplicate_warnings_entity_type", "duplicate_warnings", ["entity_type"])
    op.create_index("ix_duplicate_warnings_source_entity_id", "duplicate_warnings", ["source_entity_id"])
    op.create_index("ix_duplicate_warnings_matched_entity_id", "duplicate_warnings", ["matched_entity_id"])
    op.create_index("ix_duplicate_warnings_reason", "duplicate_warnings", ["reason"])
    op.create_index("ix_duplicate_warnings_status", "duplicate_warnings", ["status"])
    op.create_index("ix_dup_warnings_org_status", "duplicate_warnings", ["organization_id", "status"])

    op.create_table(
        "complaints",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("tracking_reference", sa.String(64), nullable=False, unique=True),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "shelter_id",
            sa.String(64),
            sa.ForeignKey("shelters.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "submitted_by_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("is_anonymous", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("is_confidential", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("category", sa.String(40), nullable=False),
        sa.Column("subject", sa.String(200), nullable=False),
        sa.Column("description", sa.Text(), nullable=False),
        sa.Column("formatted_summary", sa.Text(), nullable=True),
        sa.Column("status", sa.String(32), nullable=False, server_default="submitted"),
        sa.Column("resolution_summary", sa.Text(), nullable=True),
        sa.Column(
            "assigned_admin_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_complaints_tracking_reference", "complaints", ["tracking_reference"], unique=True)
    op.create_index("ix_complaints_organization_id", "complaints", ["organization_id"])
    op.create_index("ix_complaints_shelter_id", "complaints", ["shelter_id"])
    op.create_index("ix_complaints_submitted_by_user_id", "complaints", ["submitted_by_user_id"])
    op.create_index("ix_complaints_category", "complaints", ["category"])
    op.create_index("ix_complaints_status", "complaints", ["status"])
    op.create_index(
        "ix_complaints_status_confidential", "complaints", ["status", "is_confidential"]
    )

    op.create_table(
        "referrals",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("reference_code", sa.String(64), nullable=False, unique=True),
        sa.Column(
            "beneficiary_id",
            sa.String(64),
            sa.ForeignKey("beneficiaries.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "from_organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "to_organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "need_id",
            sa.String(64),
            sa.ForeignKey("needs.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "service_request_id",
            sa.String(64),
            sa.ForeignKey("service_requests.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("reason", sa.Text(), nullable=False),
        sa.Column("urgency", sa.String(24), nullable=False, server_default="medium"),
        sa.Column("status", sa.String(32), nullable=False, server_default="pending"),
        sa.Column("response_notes", sa.Text(), nullable=True),
        sa.Column(
            "created_by_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "updated_by_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_referrals_reference_code", "referrals", ["reference_code"], unique=True)
    op.create_index("ix_referrals_beneficiary_id", "referrals", ["beneficiary_id"])
    op.create_index("ix_referrals_from_organization_id", "referrals", ["from_organization_id"])
    op.create_index("ix_referrals_to_organization_id", "referrals", ["to_organization_id"])
    op.create_index("ix_referrals_status", "referrals", ["status"])
    op.create_index("ix_referrals_to_org_status", "referrals", ["to_organization_id", "status"])

    op.create_table(
        "field_visits",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("reference_code", sa.String(64), nullable=False, unique=True),
        sa.Column(
            "shelter_id",
            sa.String(64),
            sa.ForeignKey("shelters.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "requested_by_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "assigned_worker_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("purpose", sa.Text(), nullable=False),
        sa.Column("urgency", sa.String(24), nullable=False, server_default="medium"),
        sa.Column("preferred_date", sa.Date(), nullable=True),
        sa.Column("status", sa.String(32), nullable=False, server_default="requested"),
        sa.Column("decision_notes", sa.Text(), nullable=True),
        sa.Column(
            "decided_by_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("decided_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_field_visits_reference_code", "field_visits", ["reference_code"], unique=True)
    op.create_index("ix_field_visits_shelter_id", "field_visits", ["shelter_id"])
    op.create_index("ix_field_visits_organization_id", "field_visits", ["organization_id"])
    op.create_index("ix_field_visits_requested_by_user_id", "field_visits", ["requested_by_user_id"])
    op.create_index("ix_field_visits_assigned_worker_id", "field_visits", ["assigned_worker_id"])
    op.create_index("ix_field_visits_status", "field_visits", ["status"])
    op.create_index("ix_field_visits_shelter_status", "field_visits", ["shelter_id", "status"])

    op.create_table(
        "opportunities",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("title", sa.String(220), nullable=False),
        sa.Column("category", sa.String(40), nullable=False),
        sa.Column("description", sa.Text(), nullable=False),
        sa.Column("location", sa.String(200), nullable=True),
        sa.Column("application_url", sa.String(500), nullable=True),
        sa.Column("deadline", sa.Date(), nullable=True),
        sa.Column("is_active", sa.Boolean(), nullable=False, server_default=sa.true()),
        sa.Column("open_intent_count", sa.Integer(), nullable=False, server_default="0"),
        sa.Column("is_demo", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_opportunities_organization_id", "opportunities", ["organization_id"])
    op.create_index("ix_opportunities_category", "opportunities", ["category"])
    op.create_index("ix_opportunities_active_category", "opportunities", ["is_active", "category"])

    op.create_table(
        "notifications",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column(
            "user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("category", sa.String(32), nullable=False, server_default="system"),
        sa.Column("title_en", sa.String(220), nullable=False),
        sa.Column("title_ar", sa.String(220), nullable=False),
        sa.Column("body_en", sa.Text(), nullable=False),
        sa.Column("body_ar", sa.Text(), nullable=False),
        sa.Column("is_read", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("read_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("metadata_json", sa.JSON(), nullable=False),
        sa.Column("is_demo", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_notifications_user_id", "notifications", ["user_id"])
    op.create_index("ix_notifications_organization_id", "notifications", ["organization_id"])
    op.create_index("ix_notifications_is_read", "notifications", ["is_read"])
    op.create_index("ix_notifications_user_read", "notifications", ["user_id", "is_read"])

    op.create_table(
        "push_devices",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column(
            "user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("device_token", sa.String(512), nullable=False, unique=True),
        sa.Column("platform", sa.String(32), nullable=False, server_default="android"),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_push_devices_user_id", "push_devices", ["user_id"])

    op.create_table(
        "audit_logs",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column(
            "actor_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("actor_role", sa.String(32), nullable=True),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("action", sa.String(80), nullable=False),
        sa.Column("entity_type", sa.String(64), nullable=False),
        sa.Column("entity_id", sa.String(64), nullable=False),
        sa.Column("metadata_json", sa.JSON(), nullable=False),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_audit_logs_actor_user_id", "audit_logs", ["actor_user_id"])
    op.create_index("ix_audit_logs_organization_id", "audit_logs", ["organization_id"])
    op.create_index("ix_audit_logs_action", "audit_logs", ["action"])
    op.create_index("ix_audit_logs_entity_type", "audit_logs", ["entity_type"])
    op.create_index("ix_audit_logs_entity_id", "audit_logs", ["entity_id"])
    op.create_index("ix_audit_logs_created_at", "audit_logs", ["created_at"])
    op.create_index("ix_audit_logs_org_created", "audit_logs", ["organization_id", "created_at"])
    op.create_index("ix_audit_logs_entity", "audit_logs", ["entity_type", "entity_id"])

    op.create_table(
        "qr_tokens",
        sa.Column("id", sa.String(64), primary_key=True),
        sa.Column("jti", sa.String(64), nullable=False, unique=True),
        sa.Column(
            "beneficiary_id",
            sa.String(64),
            sa.ForeignKey("beneficiaries.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "issued_by_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("token_hash", sa.String(128), nullable=False, unique=True),
        sa.Column("expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("used_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("revoked_at", sa.DateTime(timezone=True), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_qr_tokens_jti", "qr_tokens", ["jti"], unique=True)
    op.create_index("ix_qr_tokens_beneficiary_id", "qr_tokens", ["beneficiary_id"])
    op.create_index("ix_qr_tokens_organization_id", "qr_tokens", ["organization_id"])
    op.create_index("ix_qr_tokens_expires_at", "qr_tokens", ["expires_at"])
    op.create_index("ix_qr_tokens_ben_expires", "qr_tokens", ["beneficiary_id", "expires_at"])

    op.create_table(
        "ocr_jobs",
        sa.Column("job_id", sa.String(64), primary_key=True),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "created_by_user_id",
            sa.String(64),
            sa.ForeignKey("users.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("status", sa.String(32), nullable=False, server_default="pending_review"),
        sa.Column("document_type", sa.String(64), nullable=False, server_default="unknown"),
        sa.Column("file_name", sa.String(255), nullable=False),
        sa.Column("mime_type", sa.String(80), nullable=False),
        sa.Column("size_bytes", sa.Integer(), nullable=False),
        sa.Column("storage_path", sa.String(500), nullable=True),
        sa.Column("model_used", sa.String(80), nullable=False),
        sa.Column("field_confidence_json", sa.JSON(), nullable=False),
        sa.Column("missing_fields_json", sa.JSON(), nullable=False),
        sa.Column("ambiguous_fields_json", sa.JSON(), nullable=False),
        sa.Column("extraction_warnings_json", sa.JSON(), nullable=False),
        sa.Column("source_page", sa.Integer(), nullable=False, server_default="1"),
        sa.Column("source_row", sa.Integer(), nullable=True),
        sa.Column("consent_confirmed", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column(
            "consent_record_id",
            sa.String(64),
            sa.ForeignKey("consent_records.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("retention_expires_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("document_purged", sa.Boolean(), nullable=False, server_default=sa.false()),
        sa.Column("error_code", sa.String(64), nullable=True),
        sa.Column("error_message", sa.Text(), nullable=True),
        sa.Column("created_at", sa.DateTime(timezone=True), nullable=False),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_ocr_jobs_organization_id", "ocr_jobs", ["organization_id"])
    op.create_index("ix_ocr_jobs_created_by_user_id", "ocr_jobs", ["created_by_user_id"])
    op.create_index("ix_ocr_jobs_status", "ocr_jobs", ["status"])
    op.create_index("ix_ocr_jobs_retention_expires_at", "ocr_jobs", ["retention_expires_at"])
    op.create_index("ix_ocr_jobs_org_status", "ocr_jobs", ["organization_id", "status"])
    op.create_index(
        "ix_ocr_jobs_retention", "ocr_jobs", ["document_purged", "retention_expires_at"]
    )

    op.create_table(
        "ocr_extracted_records",
        sa.Column("record_id", sa.String(64), primary_key=True),
        sa.Column(
            "job_id",
            sa.String(64),
            sa.ForeignKey("ocr_jobs.job_id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column(
            "organization_id",
            sa.String(64),
            sa.ForeignKey("organizations.id", ondelete="CASCADE"),
            nullable=False,
        ),
        sa.Column("source_page", sa.Integer(), nullable=False, server_default="1"),
        sa.Column("source_row", sa.Integer(), nullable=True),
        sa.Column("fields_json", sa.JSON(), nullable=False),
        sa.Column("field_confidence_json", sa.JSON(), nullable=False),
        sa.Column("missing_fields_json", sa.JSON(), nullable=False),
        sa.Column("ambiguous_fields_json", sa.JSON(), nullable=False),
        sa.Column("extraction_warnings_json", sa.JSON(), nullable=False),
        sa.Column(
            "verification_state",
            sa.String(40),
            nullable=False,
            server_default="unverified_model_output",
        ),
        sa.Column("verified_fields_json", sa.JSON(), nullable=False),
        sa.Column("duplicate_warnings_json", sa.JSON(), nullable=False),
        sa.Column("human_notes", sa.Text(), nullable=True),
        sa.Column(
            "imported_beneficiary_id",
            sa.String(64),
            sa.ForeignKey("beneficiaries.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column(
            "imported_aid_record_id",
            sa.String(64),
            sa.ForeignKey("aid_records.id", ondelete="SET NULL"),
            nullable=True,
        ),
        sa.Column("updated_at", sa.DateTime(timezone=True), nullable=False),
    )
    op.create_index("ix_ocr_extracted_records_job_id", "ocr_extracted_records", ["job_id"])
    op.create_index(
        "ix_ocr_extracted_records_organization_id", "ocr_extracted_records", ["organization_id"]
    )
    op.create_index(
        "ix_ocr_records_job_org", "ocr_extracted_records", ["job_id", "organization_id"]
    )


def downgrade() -> None:
    bind = op.get_bind()
    if bind.dialect.name != "sqlite":
        op.drop_constraint("fk_shelters_manager_user", "shelters", type_="foreignkey")

    for table in [
        "ocr_extracted_records",
        "ocr_jobs",
        "qr_tokens",
        "audit_logs",
        "push_devices",
        "notifications",
        "opportunities",
        "field_visits",
        "referrals",
        "complaints",
        "duplicate_warnings",
        "aid_records",
        "service_requests",
        "services",
        "needs",
        "consent_records",
        "family_members",
        "families",
        "beneficiaries",
        "refresh_tokens",
        "users",
        "shelters",
        "organizations",
    ]:
        op.drop_table(table)
