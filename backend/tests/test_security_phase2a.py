from __future__ import annotations

import inspect
from unittest.mock import MagicMock, patch

import pytest
from fastapi import HTTPException
from fastapi.testclient import TestClient
from starlette.datastructures import Headers
from starlette.requests import Request

from app.core.config import Settings
from app.core.rate_limit import SlidingWindowRateLimiter, get_client_ip
from app.main import app
from app.routers import auth as auth_router
from app.services import email_service


def _valid_prod_kwargs() -> dict:
    return {
        "environment": "production",
        "database_url": "postgresql+psycopg://app:pass@db.example.com:5432/postgres",
        "jwt_secret_key": "A" * 48,
        "otp_pepper": "B" * 48,
        "csrf_secret": "C" * 48,
        "cookie_secure": True,
    }


def test_production_settings_accepts_strong_config():
    s = Settings(_env_file=None, **_valid_prod_kwargs())
    assert s.environment == "production"
    assert s.cookie_secure is True


@pytest.mark.parametrize(
    "override",
    [
        {"jwt_secret_key": "dev-insecure-change-me-32-bytes-minimum"},
        {"otp_pepper": "dev-insecure-otp-pepper-change-me"},
        {"csrf_secret": "short-secret"},
        {"cookie_secure": False},
        {"database_url": "postgresql+psycopg://postgres:postgres@localhost:5432/postgres"},
    ],
)
def test_production_settings_rejects_insecure_values(override: dict):
    cfg = {**_valid_prod_kwargs(), **override}
    with pytest.raises(ValueError, match="Invalid production configuration"):
        Settings(_env_file=None, **cfg)


def test_development_settings_allows_defaults():
    s = Settings(_env_file=None, environment="development")
    assert s.environment == "development"


def test_unhandled_exception_returns_generic_500_with_request_id():
    route_path = "/__test_unhandled_err_phase2a"
    if not any(getattr(r, "path", None) == route_path for r in app.routes):
        @app.get(route_path)
        def _boom():
            raise RuntimeError("SECRET_SQL_TABLE_LEAK")

    client = TestClient(app, raise_server_exceptions=False)
    res = client.get(route_path, headers={"X-Request-ID": "req-test-123"})
    assert res.status_code == 500
    body = res.json()
    assert "SECRET_SQL_TABLE_LEAK" not in res.text
    assert "RuntimeError" not in res.text
    assert body["request_id"] == "req-test-123"
    assert res.headers["X-Request-ID"] == "req-test-123"


def test_otp_email_html_escapes_full_name():
    captured: dict = {}

    def _fake_post(url, headers=None, json=None, timeout=None):
        captured["json"] = json
        resp = MagicMock()
        resp.status_code = 201
        return resp

    fake_settings = Settings(_env_file=None, brevo_api_key="xkeysib-test-placeholder")
    with patch.object(email_service, "get_settings", return_value=fake_settings), patch.object(
        email_service.httpx, "post", side_effect=_fake_post
    ):
        email_service.send_otp_email(
            to_email="user@example.com",
            full_name='<a href="https://evil.example">Click</a> "Admin"',
            otp="123456",
            purpose="verify_email",
        )

    html_body = captured["json"]["htmlContent"]
    assert "<a href=" not in html_body
    assert "&lt;a href=&quot;https://evil.example&quot;&gt;Click&lt;/a&gt;" in html_body
    assert "&quot;Admin&quot;" in html_body


def test_rate_limiter_enforces_limit_and_retry_after():
    limiter = SlidingWindowRateLimiter()
    with patch("app.core.rate_limit.get_settings", return_value=Settings(_env_file=None, rate_limit_enabled=True)):
        limiter.check("login:ip:1.2.3.4", max_requests=2, window_seconds=60)
        limiter.check("login:ip:1.2.3.4", max_requests=2, window_seconds=60)
        with pytest.raises(HTTPException) as exc:
            limiter.check("login:ip:1.2.3.4", max_requests=2, window_seconds=60)
        assert exc.value.status_code == 429
        assert "Retry-After" in exc.value.headers


def _make_request(*, peer: str, xff: str | None = None) -> Request:
    headers = {"x-forwarded-for": xff} if xff is not None else {}
    scope = {
        "type": "http",
        "method": "POST",
        "path": "/api/v1/auth/login",
        "headers": Headers(headers).raw,
        "client": (peer, 12345),
    }
    return Request(scope)


def test_client_ip_ignores_spoofed_xff_when_no_trusted_proxy():
    req = _make_request(peer="198.51.100.9", xff="203.0.113.1, 10.0.0.1")
    with patch("app.core.rate_limit.get_settings", return_value=Settings(_env_file=None, trusted_proxy_hops=0)):
        assert get_client_ip(req) == "198.51.100.9"
    with patch("app.core.rate_limit.get_settings", return_value=Settings(_env_file=None, trusted_proxy_hops=1)):
        assert get_client_ip(req) == "10.0.0.1"


def test_auth_handlers_use_row_locking_and_hide_raw_db_errors():
    for fn in (
        auth_router.refresh_tokens,
        auth_router.verify_otp,
        auth_router.reset_password,
        auth_router.login,
    ):
        src = inspect.getsource(fn)
        assert "with_for_update(" in src, f"{fn.__name__} must use row-level locking"

    reg_src = inspect.getsource(auth_router.register)
    assert "Registration DB error:" not in reg_src
