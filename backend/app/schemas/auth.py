"""Authentication and user profile schemas aligned 1-to-1 with Flutter Core."""

from __future__ import annotations

from datetime import datetime
from typing import Optional

from pydantic import BaseModel, ConfigDict, EmailStr, Field

from ..models.enums import UserRole
from ..models.user import User


class LoginRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=128)


class RegisterRequest(BaseModel):
    full_name: str = Field(min_length=2, max_length=200)
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    requested_role: UserRole = UserRole.BENEFICIARY
    phone: Optional[str] = Field(default=None, max_length=40)
    organization_id: Optional[str] = Field(default=None, max_length=64)
    shelter_id: Optional[str] = Field(default=None, max_length=64)


class RefreshTokenRequest(BaseModel):
    refresh_token: str = Field(min_length=1)


class LogoutRequest(BaseModel):
    refresh_token: Optional[str] = None


class ProfileUpdateRequest(BaseModel):
    full_name: Optional[str] = Field(default=None, min_length=2, max_length=200)
    phone: Optional[str] = Field(default=None, max_length=40)
    avatar_url: Optional[str] = Field(default=None, max_length=500)


class UserResponse(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: str
    full_name: str
    email: str
    role: UserRole
    phone: Optional[str] = None
    organization_id: Optional[str] = None
    organization_name: Optional[str] = None
    shelter_id: Optional[str] = None
    shelter_name: Optional[str] = None
    avatar_url: Optional[str] = None
    is_verified: bool = False
    created_at: datetime

    @classmethod
    def from_orm_user(cls, user: User) -> "UserResponse":
        return cls(
            id=user.id,
            full_name=user.full_name,
            email=user.email,
            role=UserRole(user.role),
            phone=user.phone,
            organization_id=user.organization_id,
            organization_name=user.organization.name if user.organization else None,
            shelter_id=user.shelter_id,
            shelter_name=user.shelter.name if user.shelter else None,
            avatar_url=user.avatar_url,
            is_verified=user.is_verified,
            created_at=user.created_at,
        )


class AuthTokensResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "Bearer"
    expires_in: int
    expires_at: datetime


class AuthSessionResponse(BaseModel):
    user: UserResponse
    access_token: str
    refresh_token: str
    token_type: str = "Bearer"
    expires_in: int
    expires_at: datetime


class CurrentUserResponse(BaseModel):
    user: UserResponse
