"""Application settings, loaded from environment variables / backend/.env.

Nothing secret has a default value: the server refuses to start if a secret
is missing or too weak.
"""

import base64
from functools import lru_cache
from pathlib import Path
from typing import Annotated, Literal
from zoneinfo import ZoneInfo

from pydantic import Field, SecretStr, field_validator
from pydantic_settings import BaseSettings, NoDecode, SettingsConfigDict

BACKEND_DIR = Path(__file__).resolve().parents[2]


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=BACKEND_DIR / ".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    environment: Literal["development", "demo", "production", "test"] = "development"

    database_url: SecretStr
    test_database_url: SecretStr | None = None
    demo_database_url: SecretStr | None = None

    jwt_secret: SecretStr
    access_token_minutes: int = Field(default=15, ge=1, le=120)
    refresh_token_days: int = Field(default=14, ge=1, le=90)

    qr_master_key: SecretStr
    face_template_key: SecretStr

    cors_origins: Annotated[list[str], NoDecode] = []
    rate_limit_enabled: bool = True
    institution_timezone: str = "Asia/Kolkata"

    smtp_host: str | None = None
    smtp_port: int = 587
    smtp_username: str | None = None
    smtp_password: SecretStr | None = None
    smtp_from: str | None = None
    smtp_starttls: bool = True

    @field_validator("cors_origins", mode="before")
    @classmethod
    def _split_origins(cls, value: object) -> object:
        if isinstance(value, str):
            return [v.strip() for v in value.split(",") if v.strip()]
        return value

    @field_validator("smtp_host", "smtp_username", "smtp_from", mode="before")
    @classmethod
    def _empty_to_none(cls, value: object) -> object:
        return None if value == "" else value

    @field_validator("smtp_password", mode="before")
    @classmethod
    def _empty_secret_to_none(cls, value: object) -> object:
        return None if value == "" else value

    @field_validator("jwt_secret", "qr_master_key")
    @classmethod
    def _strong_secret(cls, value: SecretStr) -> SecretStr:
        raw = value.get_secret_value()
        if len(raw) < 32 or raw == "CHANGE_ME":
            raise ValueError("must be a random value of at least 32 characters")
        return value

    @field_validator("face_template_key")
    @classmethod
    def _aes_key(cls, value: SecretStr) -> SecretStr:
        try:
            key = base64.b64decode(value.get_secret_value(), validate=True)
        except ValueError as exc:
            raise ValueError("must be base64") from exc
        if len(key) != 32:
            raise ValueError("must decode to exactly 32 bytes (AES-256)")
        return value

    @field_validator("institution_timezone")
    @classmethod
    def _valid_tz(cls, value: str) -> str:
        ZoneInfo(value)  # raises if unknown
        return value

    @property
    def tz(self) -> ZoneInfo:
        return ZoneInfo(self.institution_timezone)

    @property
    def email_enabled(self) -> bool:
        return bool(self.smtp_host and self.smtp_from)


@lru_cache
def get_settings() -> Settings:
    return Settings()  # type: ignore[call-arg]
