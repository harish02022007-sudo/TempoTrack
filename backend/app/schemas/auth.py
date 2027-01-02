from datetime import datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, EmailStr, Field


class RegisterRequest(BaseModel):
    full_name: str = Field(min_length=2, max_length=120)
    email: EmailStr
    phone: str | None = Field(default=None, max_length=20)
    vehicle_number: str | None = Field(default=None, max_length=32)
    password: str = Field(min_length=8, max_length=128)
    preferred_language: Literal["en", "ta"] = "en"


class VerifyOtpRequest(BaseModel):
    email: EmailStr
    otp: str = Field(pattern=r"^\d{6}$")
    purpose: Literal["verify_email", "reset_password"] = "verify_email"


class ResendOtpRequest(BaseModel):
    email: EmailStr
    purpose: Literal["verify_email", "reset_password"] = "verify_email"


class LoginRequest(BaseModel):
    identifier: str = Field(min_length=3, max_length=160)
    password: str = Field(min_length=1, max_length=128)
    device_info: str | None = Field(default=None, max_length=160)


class RefreshRequest(BaseModel):
    refresh_token: str | None = None


class LogoutRequest(BaseModel):
    refresh_token: str | None = None


class ForgotPasswordRequest(BaseModel):
    email: EmailStr


class ResetPasswordRequest(BaseModel):
    email: EmailStr
    otp: str = Field(pattern=r"^\d{6}$")
    new_password: str = Field(min_length=8, max_length=128)


class UserProfileResponse(BaseModel):
    id: UUID
    email: str
    full_name: str
    phone: str | None
    role: str
    preferred_language: str
    is_active: bool
    is_email_verified: bool
    vehicle_number: str | None = None


class AuthTokenResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_in: int
    refresh_token: str | None = None
    user: UserProfileResponse


class SessionItemResponse(BaseModel):
    id: UUID
    device_info: str | None
    created_at: datetime
    expires_at: datetime


class MessageResponse(BaseModel):
    message: str
    verified: bool | None = None
