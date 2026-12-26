from dataclasses import dataclass
from uuid import UUID

import jwt
from fastapi import Depends, HTTPException, Request, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.security import decode_access_token
from app.models.auth import AppUser, Profile

_bearer = HTTPBearer(auto_error=False)


@dataclass(frozen=True)
class AuthenticatedUser:
    id: UUID
    email: str
    full_name: str
    phone: str | None
    role: str
    preferred_language: str
    is_active: bool
    is_email_verified: bool


def get_current_user(
    request: Request,
    creds: HTTPAuthorizationCredentials | None = Depends(_bearer),
    db: Session = Depends(get_db),
) -> AuthenticatedUser:
    if creds is None or creds.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing bearer access token.",
        )

    try:
        payload = decode_access_token(creds.credentials)
        user_id = UUID(str(payload["sub"]))
        token_version = int(payload.get("tv", -1))
    except (jwt.PyJWTError, KeyError, ValueError):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired access token.",
        )

    row = (
        db.query(AppUser, Profile)
        .join(Profile, Profile.id == AppUser.id)
        .filter(AppUser.id == user_id)
        .first()
    )
    if not row:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Account not found.")

    app_user, profile = row

    # Instant suspension & logout invalidation via DB-backed active flag + token_version.
    if not profile.is_active:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Your account is suspended. Contact TempoTrack support.",
        )
    if app_user.token_version != token_version:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Session has been invalidated. Please sign in again.",
        )
    if not app_user.is_email_verified:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Email verification required.",
        )

    # Set transaction-scoped identity context (re-applied by after_begin hook).
    db.info["app_user_id"] = str(profile.id)

    return AuthenticatedUser(
        id=profile.id,
        email=app_user.email,
        full_name=profile.full_name,
        phone=profile.phone,
        role=profile.platform_role,
        preferred_language=profile.preferred_language,
        is_active=profile.is_active,
        is_email_verified=app_user.is_email_verified,
    )


def require_role(*allowed_roles: str):
    def _checker(user: AuthenticatedUser = Depends(get_current_user)) -> AuthenticatedUser:
        if user.role not in allowed_roles:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Forbidden: insufficient permissions.",
            )
        return user

    return _checker
