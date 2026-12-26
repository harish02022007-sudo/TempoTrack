from __future__ import annotations

import base64
import hashlib
import hmac
import secrets
from datetime import datetime, timedelta, timezone
from typing import Any
from uuid import UUID

import jwt
from argon2 import PasswordHasher
from argon2.exceptions import InvalidHashError, VerifyMismatchError

from app.core.config import get_settings

_argon2 = PasswordHasher()
_PBKDF2_PREFIX = "pbkdf2_sha256"
_PBKDF2_ITERATIONS = 310_000


def hash_password(plain_password: str) -> str:
    """Hashes a password using Argon2id (preferred), with PBKDF2-SHA256 fallback."""
    try:
        return _argon2.hash(plain_password)
    except Exception:
        salt = secrets.token_hex(16)
        dk = hashlib.pbkdf2_hmac(
            "sha256",
            plain_password.encode("utf-8"),
            salt.encode("utf-8"),
            _PBKDF2_ITERATIONS,
        )
        return f"{_PBKDF2_PREFIX}${_PBKDF2_ITERATIONS}${salt}${base64.urlsafe_b64encode(dk).decode('ascii')}"


def verify_password(plain_password: str, stored_hash: str) -> bool:
    if not stored_hash:
        return False
    if stored_hash.startswith("$argon2"):
        try:
            return _argon2.verify(stored_hash, plain_password)
        except (VerifyMismatchError, InvalidHashError):
            return False
    if stored_hash.startswith(f"{_PBKDF2_PREFIX}$"):
        parts = stored_hash.split("$")
        if len(parts) != 4:
            return False
        _, iter_str, salt, expected_b64 = parts
        dk = hashlib.pbkdf2_hmac(
            "sha256",
            plain_password.encode("utf-8"),
            salt.encode("utf-8"),
            int(iter_str),
        )
        actual_b64 = base64.urlsafe_b64encode(dk).decode("ascii")
        return hmac.compare_digest(actual_b64, expected_b64)
    return False


def generate_otp() -> str:
    return f"{secrets.randbelow(1_000_000):06d}"


def hash_otp(user_id: UUID | str, purpose: str, otp: str, pepper: str | None = None) -> str:
    """HMAC-SHA256 OTP hashing bound to user_id and purpose using server-side OTP_PEPPER."""
    secret = (pepper if pepper is not None else get_settings().otp_pepper).encode("utf-8")
    msg = f"{user_id}:{purpose}:{otp}".encode("utf-8")
    return hmac.new(secret, msg, hashlib.sha256).hexdigest()


def verify_otp_hash(user_id: UUID | str, purpose: str, otp: str, stored_hash: str) -> bool:
    settings = get_settings()
    if hmac.compare_digest(hash_otp(user_id, purpose, otp, settings.otp_pepper), stored_hash):
        return True
    if settings.otp_pepper_previous:
        return hmac.compare_digest(
            hash_otp(user_id, purpose, otp, settings.otp_pepper_previous),
            stored_hash,
        )
    return False


def hash_refresh_token(raw_token: str) -> str:
    return hashlib.sha256(raw_token.encode("utf-8")).hexdigest()


def generate_refresh_token() -> str:
    return secrets.token_urlsafe(48)


def create_access_token(user_id: UUID, role: str, token_version: int) -> str:
    settings = get_settings()
    now = datetime.now(timezone.utc)
    exp = now + timedelta(minutes=settings.access_token_expire_minutes)
    payload: dict[str, Any] = {
        "sub": str(user_id),
        "role": role,
        "tv": token_version,
        "iat": int(now.timestamp()),
        "exp": int(exp.timestamp()),
        "type": "access",
    }
    return jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)


def decode_access_token(token: str) -> dict[str, Any]:
    settings = get_settings()
    payload = jwt.decode(
        token,
        settings.jwt_secret_key,
        algorithms=[settings.jwt_algorithm],
    )
    if payload.get("type") != "access":
        raise jwt.InvalidTokenError("Invalid token type")
    return payload


def create_csrf_token(family_id: UUID | str) -> str:
    """Signed, session-bound double-submit CSRF token."""
    nonce = secrets.token_urlsafe(24)
    sig = _sign_csrf(family_id, nonce)
    return f"{nonce}.{sig}"


def verify_csrf_token(family_id: UUID | str, cookie_token: str, header_token: str) -> bool:
    if not cookie_token or not header_token:
        return False
    if not hmac.compare_digest(cookie_token, header_token):
        return False
    if "." not in cookie_token:
        return False
    nonce, sig = cookie_token.split(".", 1)
    expected = _sign_csrf(family_id, nonce)
    return hmac.compare_digest(sig, expected)


def _sign_csrf(family_id: UUID | str, nonce: str) -> str:
    secret = get_settings().csrf_secret.encode("utf-8")
    msg = f"{family_id}:{nonce}".encode("utf-8")
    return hmac.new(secret, msg, hashlib.sha256).hexdigest()
