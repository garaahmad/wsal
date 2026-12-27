"""Need, Service, ServiceRequest, AidRecord, and DuplicateWarning ORM models."""

from __future__ import annotations

from datetime import date, datetime
from typing import Any

from sqlalchemy import (
    JSON,
    Boolean,
    Date,
    DateTime,
    Float,
    ForeignKey,
    Index,
    Integer,
    String,
    Text,
)
from sqlalchemy.orm import Mapped, mapped_column

from ..core.database import Base
from ..core.security import utc_now
from .enums import DuplicateWarningStatus, NeedStatus, ServiceRequestStatus, UrgencyLevel


class Need(Base):
    __tablename__ = "needs"
    __table_args__ = (
        Index("ix_needs_org_status_category", "organization_id", "status", "category"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True)
    reference_code: Mapped[str] = mapped_column(
        String(64), unique=True, nullable=False, index=True
    )
    beneficiary_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("beneficiaries.id", ondelete="CASCADE"), nullable=False, index=True
    )
    organization_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("organizations.id", ondelete="SET NULL"), nullable=True, index=True
    )
    shelter_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("shelters.id", ondelete="SET NULL"), nullable=True, index=True
    )
    claimed_by_organization_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("organizations.id", ondelete="SET NULL"), nullable=True, index=True
    )
    category: Mapped[str] = mapped_column(String(40), nullable=False, index=True)
    urgency: Mapped[str] = mapped_column(
        String(24), nullable=False, default=UrgencyLevel.MEDIUM.value, index=True
    )
    description: Mapped[str] = mapped_column(Text, nullable=False)
    attachments: Mapped[list[Any]] = mapped_column(JSON, nullable=False, default=list)
    status: Mapped[str] = mapped_column(
        String(32), nullable=False, default=NeedStatus.SUBMITTED.value, index=True
    )
    created_by_user_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    is_demo: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utc_now
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utc_now, onupdate=utc_now
    )


class Service(Base):
    __tablename__ = "services"
    __table_args__ = (
        Index("ix_services_org_active", "organization_id", "is_active"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True)
    organization_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True
    )
    shelter_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("shelters.id", ondelete="SET NULL"), nullable=True, index=True
    )
    name: Mapped[str] = mapped_column(String(200), nullable=False)
    category: Mapped[str] = mapped_column(String(40), nullable=False, index=True)
    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    eligibility_notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    contact_phone: Mapped[str | None] = mapped_column(String(40), nullable=True)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    is_demo: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utc_now
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utc_now, onupdate=utc_now
    )


class ServiceRequest(Base):
    __tablename__ = "service_requests"
    __table_args__ = (
        Index("ix_service_requests_org_status", "organization_id", "status"),
        Index("ix_service_requests_category_conf", "category", "is_confidential"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True)
    reference_code: Mapped[str] = mapped_column(
        String(64), unique=True, nullable=False, index=True
    )
    beneficiary_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("beneficiaries.id", ondelete="CASCADE"), nullable=False, index=True
    )
    organization_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("organizations.id", ondelete="SET NULL"), nullable=True, index=True
    )
    shelter_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("shelters.id", ondelete="SET NULL"), nullable=True, index=True
    )
    service_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("services.id", ondelete="SET NULL"), nullable=True, index=True
    )
    category: Mapped[str] = mapped_column(String(40), nullable=False, index=True)
    urgency: Mapped[str] = mapped_column(
        String(24), nullable=False, default=UrgencyLevel.MEDIUM.value
    )
    title: Mapped[str] = mapped_column(String(200), nullable=False)
    description: Mapped[str] = mapped_column(Text, nullable=False)
    is_confidential: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    status: Mapped[str] = mapped_column(
        String(32), nullable=False, default=ServiceRequestStatus.SUBMITTED.value, index=True
    )
    assigned_to_user_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="SET NULL"), nullable=True, index=True
    )
    created_by_user_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    resolution_notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    is_demo: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utc_now
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utc_now, onupdate=utc_now
    )


class AidRecord(Base):
    __tablename__ = "aid_records"
    __table_args__ = (
        Index("ix_aid_records_ben_cat_date", "beneficiary_id", "aid_category", "delivery_date"),
        Index("ix_aid_records_org_date", "organization_id", "delivery_date"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True)
    reference_code: Mapped[str] = mapped_column(
        String(64), unique=True, nullable=False, index=True
    )
    beneficiary_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("beneficiaries.id", ondelete="CASCADE"), nullable=False, index=True
    )
    organization_id: Mapped[str] = mapped_column(
        String(64), ForeignKey("organizations.id", ondelete="CASCADE"), nullable=False, index=True
    )
    shelter_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("shelters.id", ondelete="SET NULL"), nullable=True, index=True
    )
    need_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("needs.id", ondelete="SET NULL"), nullable=True
    )
    service_request_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("service_requests.id", ondelete="SET NULL"), nullable=True
    )
    aid_category: Mapped[str] = mapped_column(String(64), nullable=False, index=True)
    quantity: Mapped[int] = mapped_column(Integer, nullable=False, default=1)
    unit: Mapped[str] = mapped_column(String(40), nullable=False, default="package")
    delivery_date: Mapped[date] = mapped_column(Date, nullable=False, index=True)
    notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    delivered_by_user_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    duplicate_override_acknowledged: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=False
    )
    source_ocr_job_id: Mapped[str | None] = mapped_column(String(64), nullable=True, index=True)
    source_ocr_record_id: Mapped[str | None] = mapped_column(String(64), nullable=True)
    is_demo: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utc_now
    )


class DuplicateWarningRecord(Base):
    __tablename__ = "duplicate_warnings"
    __table_args__ = (
        Index("ix_dup_warnings_org_status", "organization_id", "status"),
    )

    id: Mapped[str] = mapped_column(String(64), primary_key=True)
    organization_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("organizations.id", ondelete="SET NULL"), nullable=True, index=True
    )
    entity_type: Mapped[str] = mapped_column(String(32), nullable=False, index=True)
    source_entity_id: Mapped[str] = mapped_column(String(64), nullable=False, index=True)
    matched_entity_id: Mapped[str] = mapped_column(String(64), nullable=False, index=True)
    reason: Mapped[str] = mapped_column(String(64), nullable=False, index=True)
    matched_fields: Mapped[list[Any]] = mapped_column(JSON, nullable=False, default=list)
    match_score: Mapped[float] = mapped_column(Float, nullable=False, default=0.0)
    summary: Mapped[str] = mapped_column(Text, nullable=False)
    status: Mapped[str] = mapped_column(
        String(32), nullable=False, default=DuplicateWarningStatus.OPEN.value, index=True
    )
    reviewed_by_user_id: Mapped[str | None] = mapped_column(
        String(64), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    review_notes: Mapped[str | None] = mapped_column(Text, nullable=True)
    reviewed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utc_now
    )
