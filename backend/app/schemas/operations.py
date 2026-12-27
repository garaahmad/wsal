"""Needs, Services, ServiceRequests, AidRecords, and DuplicateWarning schemas."""

from __future__ import annotations

from datetime import date, datetime
from typing import Literal, Optional

from pydantic import BaseModel, ConfigDict, Field

from ..models.enums import (
    DuplicateReason,
    DuplicateWarningStatus,
    NeedCategory,
    NeedStatus,
    ServiceCategory,
    ServiceRequestStatus,
    UrgencyLevel,
)


class NeedCreateRequest(BaseModel):
    beneficiary_id: Optional[str] = None
    shelter_id: Optional[str] = None
    category: NeedCategory
    urgency: UrgencyLevel = UrgencyLevel.MEDIUM
    description: str = Field(min_length=3, max_length=3000)
    attachments: list[str] = Field(default_factory=list)


class NeedStatusUpdateRequest(BaseModel):
    status: NeedStatus


class NeedResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    reference_code: str
    beneficiary_id: str
    organization_id: Optional[str] = None
    shelter_id: Optional[str] = None
    claimed_by_organization_id: Optional[str] = None
    category: NeedCategory
    urgency: UrgencyLevel
    description: str
    attachments: list[str] = Field(default_factory=list)
    status: NeedStatus
    is_demo: bool = False
    created_at: datetime
    updated_at: datetime


class ServiceCatalogCreateRequest(BaseModel):
    name: str = Field(min_length=2, max_length=200)
    category: ServiceCategory
    description: Optional[str] = None
    shelter_id: Optional[str] = None
    eligibility_notes: Optional[str] = None
    contact_phone: Optional[str] = None
    is_active: bool = True


class ServiceCatalogToggleRequest(BaseModel):
    is_active: bool


class ServiceCatalogResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    organization_id: str
    shelter_id: Optional[str] = None
    name: str
    category: ServiceCategory
    description: Optional[str] = None
    eligibility_notes: Optional[str] = None
    contact_phone: Optional[str] = None
    is_active: bool
    created_at: datetime


class ServiceRequestCreateRequest(BaseModel):
    beneficiary_id: Optional[str] = None
    organization_id: Optional[str] = None
    shelter_id: Optional[str] = None
    service_id: Optional[str] = None
    category: ServiceCategory
    urgency: UrgencyLevel = UrgencyLevel.MEDIUM
    title: str = Field(min_length=3, max_length=200)
    description: str = Field(min_length=3, max_length=4000)
    is_confidential: Optional[bool] = None


class ServiceRequestUpdateRequest(BaseModel):
    status: Optional[ServiceRequestStatus] = None
    assigned_to_user_id: Optional[str] = None
    resolution_notes: Optional[str] = None


class ServiceRequestResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    reference_code: str
    beneficiary_id: str
    organization_id: Optional[str] = None
    shelter_id: Optional[str] = None
    service_id: Optional[str] = None
    category: ServiceCategory
    urgency: UrgencyLevel
    title: str
    description: str
    is_confidential: bool
    status: ServiceRequestStatus
    assigned_to_user_id: Optional[str] = None
    resolution_notes: Optional[str] = None
    is_demo: bool = False
    created_at: datetime
    updated_at: datetime


class AidRecordCreateRequest(BaseModel):
    beneficiary_id: str
    aid_category: str = Field(min_length=2, max_length=64)
    quantity: int = Field(default=1, ge=1, le=10000)
    unit: str = Field(default="package", max_length=40)
    delivery_date: Optional[date] = None
    shelter_id: Optional[str] = None
    need_id: Optional[str] = None
    service_request_id: Optional[str] = None
    notes: Optional[str] = None
    duplicate_override_acknowledged: bool = False


class AidRecordResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    reference_code: str
    beneficiary_id: str
    organization_id: str
    shelter_id: Optional[str] = None
    need_id: Optional[str] = None
    service_request_id: Optional[str] = None
    aid_category: str
    quantity: int
    unit: str
    delivery_date: date
    notes: Optional[str] = None
    duplicate_override_acknowledged: bool = False
    is_demo: bool = False
    created_at: datetime


class DuplicateCheckRequest(BaseModel):
    full_name: Optional[str] = None
    beneficiary_reference: Optional[str] = None
    phone_number: Optional[str] = None
    shelter: Optional[str] = None
    family_size: Optional[int] = Field(default=None, ge=1, le=50)
    aid_category: Optional[str] = None
    aid_delivery_date: Optional[str] = None


class DuplicateWarningResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    organization_id: Optional[str] = None
    entity_type: str
    source_entity_id: str
    matched_entity_id: str
    reason: DuplicateReason
    matched_fields: list[str]
    match_score: float
    summary: str
    status: DuplicateWarningStatus
    review_notes: Optional[str] = None
    reviewed_at: Optional[datetime] = None
    auto_merge_allowed: Literal[False] = False
    created_at: datetime


class DuplicateReviewRequest(BaseModel):
    status: DuplicateWarningStatus
    review_notes: Optional[str] = Field(default=None, max_length=1000)
