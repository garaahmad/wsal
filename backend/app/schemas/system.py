"""Notifications, QR verification, Analytics, Statistics, and AuditLog schemas."""

from __future__ import annotations

from datetime import datetime
from typing import Any, Optional

from pydantic import BaseModel, ConfigDict, Field

from ..models.enums import NotificationCategory


class NotificationResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    user_id: str
    organization_id: Optional[str] = None
    category: NotificationCategory
    title_en: str
    title_ar: str
    body_en: str
    body_ar: str
    is_read: bool
    read_at: Optional[datetime] = None
    is_demo: bool = False
    created_at: datetime


class PushDeviceRegisterRequest(BaseModel):
    device_token: str = Field(min_length=8, max_length=512)
    platform: str = Field(default="android", max_length=32)


class QrTokenIssueRequest(BaseModel):
    beneficiary_id: Optional[str] = None


class QrTokenResponse(BaseModel):
    token: str
    jti: str
    beneficiary_id: str
    beneficiary_reference: str
    expires_at: datetime


class QrVerifyRequest(BaseModel):
    token: str = Field(min_length=10)
    mark_used: bool = False


class QrVerifyResponse(BaseModel):
    valid: bool
    beneficiary_id: str
    beneficiary_reference: str
    full_name: str
    shelter_id: Optional[str] = None
    organization_id: Optional[str] = None
    expires_at: datetime
    verified_at: datetime


class AuditLogResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    actor_user_id: Optional[str] = None
    actor_role: Optional[str] = None
    organization_id: Optional[str] = None
    action: str
    entity_type: str
    entity_id: str
    metadata_json: dict[str, Any] = Field(default_factory=dict)
    created_at: datetime


class StatisticsResponse(BaseModel):
    scope: str
    organizations_count: int
    shelters_count: int
    beneficiaries_count: int
    families_count: int
    open_needs_count: int
    fulfilled_needs_count: int
    service_requests_count: int
    aid_records_count: int
    open_duplicate_warnings_count: int
    active_opportunities_count: int
    needs_by_category: dict[str, int]
    aid_by_category: dict[str, int]
