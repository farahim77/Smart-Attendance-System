import uuid
from typing import Annotated, Literal

from pydantic import BaseModel, ConfigDict, StringConstraints

from app.models import UserRole

Email = Annotated[str, StringConstraints(strip_whitespace=True, to_lower=True, min_length=3, max_length=254)]
Password = Annotated[str, StringConstraints(min_length=1, max_length=128)]
OpaqueToken = Annotated[str, StringConstraints(min_length=16, max_length=200)]


class UserOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: uuid.UUID
    email: str
    full_name: str
    role: UserRole
    must_change_password: bool


class LoginRequest(BaseModel):
    email: Email
    password: Password


class TokenResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: Literal["bearer"] = "bearer"
    expires_in: int
    user: UserOut


class RefreshRequest(BaseModel):
    refresh_token: OpaqueToken


class ChangePasswordRequest(BaseModel):
    current_password: Password
    new_password: Password


class ForgotPasswordRequest(BaseModel):
    email: Email


class ResetPasswordRequest(BaseModel):
    email: Email
    code: Annotated[str, StringConstraints(strip_whitespace=True, to_upper=True, min_length=8, max_length=8)]
    new_password: Password


class MessageResponse(BaseModel):
    message: str
