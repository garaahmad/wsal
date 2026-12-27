"""Organization, Shelter, and privacy-safe operational map location schemas."""

from __future__ import annotations

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, ConfigDict, Field

from ..models.enums import OrganizationStatus


class OrganizationCreate(BaseModel):
    code: str = Field(min_length=2, max_length=64)
    name: str = Field(min_length=2, max_length=200)
    description: Optional[str] = None
    contact_email: Optional[str] = None
    contact_phone: Optional[str] = None
    region: Optional[str] = None


class OrganizationStatusUpdate(BaseModel):
    status: OrganizationStatus


class OrganizationResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    code: str
    name: str
    description: Optional[str] = None
    contact_email: Optional[str] = None
    contact_phone: Optional[str] = None
    region: Optional[str] = None
    status: OrganizationStatus
    is_demo: bool = False
    created_at: datetime


class ShelterCreate(BaseModel):
    code: str = Field(min_length=2, max_length=64)
    name: str = Field(min_length=2, max_length=200)
    region: str = Field(min_length=2, max_length=120)
    address: Optional[str] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    capacity_families: int = Field(default=100, ge=1, le=50000)
    organization_id: Optional[str] = None
    contact_phone: Optional[str] = None
    utilities: list[str] = Field(default_factory=list)


class ShelterResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    code: str
    name: str
    region: str
    address: Optional[str] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    capacity_families: int
    registered_families_count: int = 0
    organization_id: Optional[str] = None
    manager_user_id: Optional[str] = None
    contact_phone: Optional[str] = None
    utilities: list[str] = Field(default_factory=list)
    is_active: bool = True
    is_demo: bool = False


class OperationalLocationResponse(BaseModel):
    """Privacy-safe operational map location (shelters & authorized facilities ONLY)."""

    id: str
    name: str
    location_type: str
    region: str
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    capacity_families: Optional[int] = None
    registered_families_count: Optional[int] = None
    contact_phone: Optional[str] = None
    utilities: list[str] = Field(default_factory=list)
