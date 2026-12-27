from functools import lru_cache
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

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

    @property
    def cors_origin_list(self) -> list[str]:
        return [o.strip().rstrip("/") for o in self.cors_origins.split(",") if o.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
