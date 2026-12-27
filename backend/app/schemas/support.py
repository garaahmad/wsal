"""Complaints, AI Complaint Formatting, Referrals, Field Visits, and Opportunities schemas."""

from __future__ import annotations

from datetime import date, datetime
from typing import Optional

from pydantic import BaseModel, ConfigDict, Field

from ..models.enums import (
    ComplaintCategory,
    ComplaintStatus,
    FieldVisitStatus,
    OpportunityCategory,
    ReferralStatus,
    UrgencyLevel,
)


class AnonymousComplaintCreateRequest(BaseModel):
    category: ComplaintCategory
    subject: str = Field(min_length=3, max_length=200)
    description: str = Field(min_length=10, max_length=5000)
    organization_id: Optional[str] = None
    shelter_id: Optional[str] = None
    formatted_summary: Optional[str] = None


class ConfidentialComplaintCreateRequest(BaseModel):
    category: ComplaintCategory
    subject: str = Field(min_length=3, max_length=200)
    description: str = Field(min_length=10, max_length=5000)
    organization_id: Optional[str] = None
    shelter_id: Optional[str] = None
    is_anonymous: bool = False
    formatted_summary: Optional[str] = None


class ComplaintTrackResponse(BaseModel):
    """Public tracking response — NEVER exposes submitter identity or internal notes."""

    tracking_reference: str
    category: ComplaintCategory
    status: ComplaintStatus
    resolution_summary: Optional[str] = None
    created_at: datetime
    updated_at: datetime


class ComplaintAdminResponse(BaseModel):
    """Confidential complaint details visible ONLY to SUPER_ADMIN."""

    model_config = ConfigDict(from_attributes=True)

    id: str
    tracking_reference: str
    organization_id: Optional[str] = None
    shelter_id: Optional[str] = None
    submitted_by_user_id: Optional[str] = None
    is_anonymous: bool
    is_confidential: bool
    category: ComplaintCategory
    subject: str
    description: str
    formatted_summary: Optional[str] = None
    status: ComplaintStatus
    resolution_summary: Optional[str] = None
    created_at: datetime
    updated_at: datetime


class ComplaintStatusUpdateRequest(BaseModel):
    status: ComplaintStatus
    resolution_summary: Optional[str] = Field(default=None, max_length=2000)


class AiComplaintFormatRequest(BaseModel):
    raw_text: str = Field(min_length=5, max_length=5000)
    language: str = Field(default="en", pattern="^(en|ar)$")
    category_hint: Optional[ComplaintCategory] = None


class AiComplaintFormatResponse(BaseModel):
    suggested_category: ComplaintCategory
    formatted_subject: str
    formatted_description: str
    ai_assisted: bool
    model_used: str
    review_required: bool = True


class ReferralCreateRequest(BaseModel):
    beneficiary_id: str
    to_organization_id: str
    need_id: Optional[str] = None
    service_request_id: Optional[str] = None
    reason: str = Field(min_length=3, max_length=2000)
    urgency: UrgencyLevel = UrgencyLevel.MEDIUM


class ReferralStatusUpdateRequest(BaseModel):
    status: ReferralStatus
    response_notes: Optional[str] = Field(default=None, max_length=2000)


class ReferralResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    reference_code: str
    beneficiary_id: str
    from_organization_id: Optional[str] = None
    to_organization_id: str
    need_id: Optional[str] = None
    service_request_id: Optional[str] = None
    reason: str
    urgency: UrgencyLevel
    status: ReferralStatus
    response_notes: Optional[str] = None
    created_at: datetime
    updated_at: datetime


class FieldVisitCreateRequest(BaseModel):
    shelter_id: str
    organization_id: Optional[str] = None
    purpose: str = Field(min_length=5, max_length=2000)
    urgency: UrgencyLevel = UrgencyLevel.MEDIUM
    preferred_date: Optional[date] = None


class FieldVisitDecisionRequest(BaseModel):
    status: FieldVisitStatus
    assigned_worker_id: Optional[str] = None
    decision_notes: Optional[str] = Field(default=None, max_length=2000)


class FieldVisitResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    reference_code: str
    shelter_id: str
    organization_id: Optional[str] = None
    requested_by_user_id: str
    assigned_worker_id: Optional[str] = None
    purpose: str
    urgency: UrgencyLevel
    preferred_date: Optional[date] = None
    status: FieldVisitStatus
    decision_notes: Optional[str] = None
    decided_at: Optional[datetime] = None
    created_at: datetime
    updated_at: datetime


class OpportunityCreateRequest(BaseModel):
    title: str = Field(min_length=3, max_length=220)
    category: OpportunityCategory
    description: str = Field(min_length=5, max_length=4000)
    location: Optional[str] = None
    application_url: Optional[str] = None
    deadline: Optional[date] = None


class OpportunityResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    organization_id: str
    title: str
    category: OpportunityCategory
    description: str
    location: Optional[str] = None
    application_url: Optional[str] = None
    deadline: Optional[date] = None
    is_active: bool
    open_intent_count: int
    is_demo: bool = False
    created_at: datetime
