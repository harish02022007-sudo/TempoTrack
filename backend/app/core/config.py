from functools import lru_cache
from typing import Literal

from pydantic import model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

_INSECURE_SECRET_DEFAULTS = frozenset(
    {
        "",
        "dev-insecure-change-me-32-bytes-minimum",
        "dev-insecure-otp-pepper-change-me",
        "dev-insecure-csrf-secret-change-me",
        "change_me",
        "change-me",
        "change_me_to_strong_random_secret",
        "change_me_to_strong_random_pepper",
        "change_me_to_strong_random_csrf_secret",
    }
)


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    environment: Literal["development", "test", "production"] = "development"

    database_url: str = "postgresql+psycopg://postgres:postgres@localhost:5432/postgres"

    jwt_secret_key: str = "dev-insecure-change-me-32-bytes-minimum"
    jwt_algorithm: str = "HS256"
    access_token_expire_minutes: int = 15
    refresh_token_expire_days: int = 7

    otp_pepper: str = "dev-insecure-otp-pepper-change-me"
    otp_pepper_previous: str = ""
    otp_expire_minutes: int = 5
    otp_max_attempts: int = 5
    otp_resend_cooldown_seconds: int = 60

    csrf_secret: str = "dev-insecure-csrf-secret-change-me"

    smtp_host: str = "localhost"
    smtp_port: int = 1025
    smtp_username: str = ""
    smtp_password: str = ""
    smtp_sender_email: str = "no-reply@tempotrack.local"
    smtp_sender_name: str = "TempoTrack"
    smtp_use_tls: bool = False
    smtp_timeout_seconds: int = 15

    # HTTPS email API (bypasses Render Free Tier blocked SMTP ports 25/465/587)
    brevo_api_key: str = ""

    frontend_url: str = "http://localhost:5173"
    cors_origins: str = "http://localhost:5173,http://127.0.0.1:5173,http://localhost:5555,http://127.0.0.1:5555,http://localhost:5556,http://127.0.0.1:5556"
    cookie_secure: bool = False
    cookie_samesite: str = "lax"

    # Rate limiting (in-memory, single-instance friendly for Render Free)
    rate_limit_enabled: bool = True
    trusted_proxy_hops: int = 0

    # Android APK in-app update metadata (GitHub Releases, ₹0 cost)
    app_latest_version: str = "1.0.0"
    app_min_version: str = "1.0.0"
    app_download_url: str = "https://github.com/harish02022007-sudo/TempoTrack/releases/latest/download/app-release.apk"
    app_release_notes: str = "Bug fixes, sync improvements, Edit Trip, and improved payment trip picker."

    @model_validator(mode="after")
    def _validate_production_security(self) -> "Settings":
        if self.environment != "production":
            return self

        errors: list[str] = []

        for field_name in ("jwt_secret_key", "otp_pepper", "csrf_secret"):
            val = (getattr(self, field_name) or "").strip()
            if val.lower() in _INSECURE_SECRET_DEFAULTS:
                errors.append(f"{field_name.upper()} must not use a default or placeholder value in production.")
            elif len(val) < 32:
                errors.append(f"{field_name.upper()} must be at least 32 characters in production.")

        if not self.cookie_secure:
            errors.append("COOKIE_SECURE must be true in production.")

        db_lower = (self.database_url or "").strip().lower()
        if not db_lower or "localhost" in db_lower or "127.0.0.1" in db_lower or "change_me" in db_lower:
            errors.append("DATABASE_URL must point to a valid non-local database in production.")

        if errors:
            raise ValueError("Invalid production configuration: " + "; ".join(errors))
        return self

    @property
    def cors_origin_list(self) -> list[str]:
        return [o.strip().rstrip("/") for o in self.cors_origins.split(",") if o.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
