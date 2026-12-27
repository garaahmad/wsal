"""Beneficiary, Family, FamilyMember, and Consent schemas."""

from __future__ import annotations

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, ConfigDict, Field

from ..models.enums import NeedCategory


class FamilyMemberInput(BaseModel):
    full_name: str = Field(min_length=2, max_length=200)
    relationship_to_head: str = Field(default="member", max_length=80)
    age: Optional[int] = Field(default=None, ge=0, le=130)
    gender: Optional[str] = Field(default=None, max_length=32)
    has_disability: bool = False
    medical_notes: Optional[str] = None


class FamilyMemberResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    full_name: str
    relationship_to_head: str
    age: Optional[int] = None
    gender: Optional[str] = None
    has_disability: bool = False
    medical_notes: Optional[str] = None


class ConsentInput(BaseModel):
    data_processing_consented: bool
    aid_coordination_consented: bool = True
    consent_version: str = Field(default="1.0", max_length=32)


class BeneficiaryRegisterRequest(BaseModel):
    full_name: str = Field(min_length=2, max_length=200)
    family_name: Optional[str] = Field(default=None, max_length=200)
    shelter_id: Optional[str] = None
    organization_id: Optional[str] = None
    phone_number: Optional[str] = Field(default=None, max_length=40)
    alternative_contact: Optional[str] = Field(default=None, max_length=120)
    national_id: Optional[str] = Field(default=None, max_length=64)
    household_size: Optional[int] = Field(default=None, ge=1, le=50)
    household_members: list[FamilyMemberInput] = Field(default_factory=list)
    selected_needs: list[NeedCategory] = Field(default_factory=list)
    special_notes: Optional[str] = None
    consent: ConsentInput


class FamilyCreateRequest(BaseModel):
    beneficiary_id: str
    family_name: str = Field(min_length=2, max_length=200)
    head_of_household_name: str = Field(min_length=2, max_length=200)
    shelter_id: Optional[str] = None
    household_size: Optional[int] = Field(default=None, ge=1, le=50)
    special_notes: Optional[str] = None
    members: list[FamilyMemberInput] = Field(default_factory=list)


class FamilyResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    reference_code: str
    beneficiary_id: str
    organization_id: Optional[str] = None
    shelter_id: Optional[str] = None
    family_name: str
    head_of_household_name: str
    household_size: int
    special_notes: Optional[str] = None
    members: list[FamilyMemberResponse] = Field(default_factory=list)
    created_at: datetime


class BeneficiaryResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    reference_code: str
    user_id: Optional[str] = None
    organization_id: Optional[str] = None
    shelter_id: Optional[str] = None
    full_name: str
    phone_number: Optional[str] = None
    alternative_contact: Optional[str] = None
    is_verified: bool = False
    is_demo: bool = False
    families: list[FamilyResponse] = Field(default_factory=list)
    duplicate_warnings_count: int = 0
    created_at: datetime
