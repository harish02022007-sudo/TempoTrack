from __future__ import annotations

import logging
import uuid
from datetime import datetime, timedelta, timezone
from urllib.parse import urlparse

from fastapi import APIRouter, Depends, HTTPException, Request, Response, status
from sqlalchemy import func, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.database import get_db
from app.core.dependencies import AuthenticatedUser, get_current_user
from app.core.rate_limit import get_client_ip, rate_limiter
from app.core.security import (
    create_access_token,
    create_csrf_token,
    generate_otp,
    generate_refresh_token,
    hash_otp,
    hash_password,
    hash_refresh_token,
    verify_csrf_token,
    verify_otp_hash,
    verify_password,
)
from app.models.auth import AppUser, AuthAuditLog, EmailOtp, Profile, RefreshToken
from app.schemas.auth import (
    AuthTokenResponse,
    ForgotPasswordRequest,
    LoginRequest,
    LogoutRequest,
    MessageResponse,
    RefreshRequest,
    RegisterRequest,
    ResendOtpRequest,
    ResetPasswordRequest,
    SessionItemResponse,
    UserProfileResponse,
    VerifyOtpRequest,
)
from app.services.email_service import EmailDeliveryError, send_otp_email

router = APIRouter(prefix="/auth", tags=["Authentication"])
logger = logging.getLogger("tempotrack.auth")

REFRESH_COOKIE = "tt_refresh"
CSRF_COOKIE = "tt_csrf"
MAX_FAILED_LOGINS = 5
LOCKOUT_MINUTES = 15


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


def _norm_email(raw: str) -> str:
    return raw.strip().lower()


def _audit(
    db: Session,
    event_type: str,
    event_status: str,
    user_id: uuid.UUID | None = None,
    metadata: dict | None = None,
) -> None:
    db.add(
        AuthAuditLog(
            user_id=user_id,
            event_type=event_type,
            event_status=event_status,
            metadata_=metadata or {},
        )
    )


def _validate_origin_if_cookie_client(request: Request) -> None:
    """Strict Origin check (falling back to Referer origin) for browser cookie requests."""
    settings = get_settings()
    allowed = set(settings.cors_origin_list)
    origin = request.headers.get("origin")
    if origin:
        if origin.rstrip("/") not in allowed:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Origin not allowed.")
        return
    referer = request.headers.get("referer")
    if referer:
        parsed = urlparse(referer)
        ref_origin = f"{parsed.scheme}://{parsed.netloc}".rstrip("/")
        if ref_origin not in allowed:
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Referer origin not allowed.")
        return
    raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Missing Origin header.")


def _set_auth_cookies(response: Response, raw_refresh: str, family_id: uuid.UUID) -> None:
    settings = get_settings()
    max_age = settings.refresh_token_expire_days * 86400
    response.set_cookie(
        key=REFRESH_COOKIE,
        value=raw_refresh,
        httponly=True,
        secure=settings.cookie_secure,
        samesite=settings.cookie_samesite,
        path="/api/v1/auth",
        max_age=max_age,
    )
    response.set_cookie(
        key=CSRF_COOKIE,
        value=create_csrf_token(family_id),
        httponly=False,
        secure=settings.cookie_secure,
        samesite=settings.cookie_samesite,
        path="/",
        max_age=max_age,
    )


def _clear_auth_cookies(response: Response) -> None:
    response.delete_cookie(REFRESH_COOKIE, path="/api/v1/auth")
    response.delete_cookie(CSRF_COOKIE, path="/")


def _normalize_vehicle_number(raw: str | None) -> str | None:
    cleaned = " ".join((raw or "").strip().upper().split())
    return cleaned if len(cleaned) >= 4 else None


def _get_driver_vehicle_number(db: Session, user_id: uuid.UUID) -> str | None:
    try:
        row = db.execute(
            text(
                """
                SELECT v.registration_no
                  FROM public.vehicles v
                  JOIN public.business_members bm ON bm.business_id = v.business_id
                 WHERE bm.user_id = :uid
                   AND bm.is_active = TRUE
                   AND v.deleted_at IS NULL
                   AND v.is_active = TRUE
                 ORDER BY v.updated_at DESC, v.created_at DESC
                 LIMIT 1
                """
            ),
            {"uid": str(user_id)},
        ).fetchone()
        return str(row[0]) if row and row[0] else None
    except Exception:
        return None


def _upsert_driver_vehicle_number(
    db: Session,
    *,
    user_id: uuid.UUID,
    full_name: str,
    vehicle_number: str,
) -> str:
    reg_no = vehicle_number.strip().upper()
    row = db.execute(
        text(
            """
            SELECT business_id
              FROM public.business_members
             WHERE user_id = :uid AND is_active = TRUE
             ORDER BY created_at ASC
             LIMIT 1
            """
        ),
        {"uid": str(user_id)},
    ).fetchone()
    if row:
        biz_id = row[0]
    else:
        biz_name = (full_name.strip() or "Driver") + " Transport"
        created = db.execute(
            text(
                """
                INSERT INTO public.businesses (name, currency, location)
                VALUES (:name, 'INR', 'Tamil Nadu, India')
                RETURNING id
                """
            ),
            {"name": biz_name},
        ).fetchone()
        biz_id = created[0]
        db.execute(
            text(
                """
                INSERT INTO public.business_members (business_id, user_id, role, is_active)
                VALUES (:bid, :uid, 'owner', TRUE)
                ON CONFLICT (business_id, user_id) DO NOTHING
                """
            ),
            {"bid": str(biz_id), "uid": str(user_id)},
        )

    existing_vehicle = db.execute(
        text(
            """
            SELECT id
              FROM public.vehicles
             WHERE business_id = :bid AND deleted_at IS NULL
             ORDER BY updated_at DESC, created_at DESC
             LIMIT 1
            """
        ),
        {"bid": str(biz_id)},
    ).fetchone()
    if existing_vehicle:
        db.execute(
            text(
                """
                UPDATE public.vehicles
                   SET registration_no = :reg_no,
                       is_active = TRUE
                 WHERE id = :vid
                """
            ),
            {"vid": str(existing_vehicle[0]), "reg_no": reg_no},
        )
    else:
        db.execute(
            text(
                """
                INSERT INTO public.vehicles (business_id, registration_no, vehicle_name, fuel_type, is_active)
                VALUES (:bid, :reg_no, :vname, 'Diesel', TRUE)
                """
            ),
            {"bid": str(biz_id), "reg_no": reg_no, "vname": f"{full_name.strip() or 'Driver'} Tempo"},
        )
    return reg_no


def _to_user_response(app_user: AppUser, profile: Profile, vehicle_number: str | None = None) -> UserProfileResponse:
    return UserProfileResponse(
        id=profile.id,
        email=app_user.email,
        full_name=profile.full_name,
        phone=profile.phone,
        role=profile.platform_role,
        preferred_language=profile.preferred_language,
        is_active=profile.is_active,
        is_email_verified=app_user.is_email_verified,
        vehicle_number=vehicle_number,
    )


def _issue_otp_and_send(db: Session, user: AppUser, profile: Profile, purpose: str) -> None:
    settings = get_settings()
    now = _utcnow()

    # Check 60s resend cooldown on active OTP
    latest = (
        db.query(EmailOtp)
        .filter(EmailOtp.user_id == user.id, EmailOtp.purpose == purpose)
        .order_by(EmailOtp.created_at.desc())
        .first()
    )
    if latest and (now - latest.created_at).total_seconds() < settings.otp_resend_cooldown_seconds:
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail=f"Please wait {settings.otp_resend_cooldown_seconds} seconds before requesting another OTP.",
        )

    # Invalidate previous unused OTPs for this user & purpose
    db.query(EmailOtp).filter(
        EmailOtp.user_id == user.id,
        EmailOtp.purpose == purpose,
        EmailOtp.used_at.is_(None),
    ).update({"used_at": now})

    otp = generate_otp()
    otp_row = EmailOtp(
        user_id=user.id,
        otp_hash=hash_otp(user.id, purpose, otp),
        purpose=purpose,
        expires_at=now + timedelta(minutes=settings.otp_expire_minutes),
        resend_count=(latest.resend_count + 1) if latest else 0,
    )
    db.add(otp_row)
    db.commit()

    try:
        send_otp_email(to_email=user.email, full_name=profile.full_name, otp=otp, purpose=purpose)
    except EmailDeliveryError:
        # Delete undelivered OTP so it cannot be guessed; keep pending unverified user safe.
        db.delete(otp_row)
        _audit(db, "OTP_SEND_FAILED", "failure", user_id=user.id, metadata={"purpose": purpose})
        db.commit()
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Could not send verification email right now. Please try Resend OTP.",
        )


@router.post("/register", response_model=MessageResponse, status_code=status.HTTP_202_ACCEPTED)
def register(payload: RegisterRequest, request: Request, db: Session = Depends(get_db)):
    email = _norm_email(str(payload.email))
    ip = get_client_ip(request)
    rate_limiter.check(f"register:ip:{ip}", max_requests=10, window_seconds=300)
    rate_limiter.check(f"register:email:{email}", max_requests=5, window_seconds=300)
    generic = MessageResponse(
        message="If this email is eligible, a 6-digit verification code has been sent."
    )

    existing = db.query(AppUser).filter(func.lower(func.btrim(AppUser.email)) == email).first()
    if existing:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="This account has already been registered. Please login.",
        )

    user_id = uuid.uuid4()
    profile = Profile(
        id=user_id,
        full_name=payload.full_name.strip(),
        phone=(payload.phone or "").strip() or None,
        preferred_language=payload.preferred_language,
        platform_role="driver",  # Public signup ALWAYS creates driver.
        is_active=True,
    )
    app_user = AppUser(
        id=user_id,
        email=email,
        password_hash=hash_password(payload.password),
        is_email_verified=False,
        password_reset_required=False,
        token_version=1,
    )
    try:
        db.add(profile)
        db.flush()
        db.add(app_user)
        db.flush()
        veh_no = _normalize_vehicle_number(payload.vehicle_number)
        if veh_no:
            _upsert_driver_vehicle_number(
                db,
                user_id=user_id,
                full_name=profile.full_name,
                vehicle_number=veh_no,
            )
        _audit(db, "REGISTER", "success", user_id=user_id, metadata={"role": "driver"})
        db.commit()
    except IntegrityError as exc:
        db.rollback()
        orig = str(getattr(exc, "orig", exc))
        orig_lower = orig.lower()
        # Duplicate-email race: tell the user cleanly to log in.
        if "uq_app_users_email_norm" in orig_lower or "duplicate key" in orig_lower:
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="This account has already been registered. Please login.",
            )
        request_id = getattr(request.state, "request_id", None)
        logger.error("Registration IntegrityError request_id=%s err=%s", request_id, orig)
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail="Could not complete registration. Please try again later.",
        )

    _issue_otp_and_send(db, app_user, profile, "verify_email")
    return generic


@router.post("/verify-otp", response_model=MessageResponse)
def verify_otp(payload: VerifyOtpRequest, request: Request, db: Session = Depends(get_db)):
    email = _norm_email(str(payload.email))
    ip = get_client_ip(request)
    rate_limiter.check(f"verify_otp:ip:{ip}", max_requests=20, window_seconds=300)
    rate_limiter.check(f"verify_otp:email:{email}", max_requests=10, window_seconds=300)
    settings = get_settings()
    now = _utcnow()

    user = db.query(AppUser).filter(func.lower(func.btrim(AppUser.email)) == email).first()
    if not user:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid or expired OTP.")

    otp_row = (
        db.query(EmailOtp)
        .filter(
            EmailOtp.user_id == user.id,
            EmailOtp.purpose == payload.purpose,
            EmailOtp.used_at.is_(None),
        )
        .order_by(EmailOtp.created_at.desc())
        .with_for_update()
        .first()
    )
    if not otp_row or otp_row.expires_at < now:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid or expired OTP.")
    if otp_row.attempts >= settings.otp_max_attempts:
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail="Too many invalid OTP attempts. Please request a new code.",
        )

    if not verify_otp_hash(user.id, payload.purpose, payload.otp, otp_row.otp_hash):
        otp_row.attempts += 1
        _audit(db, "OTP_VERIFY_FAIL", "failure", user_id=user.id, metadata={"purpose": payload.purpose})
        db.commit()
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid or expired OTP.")

    otp_row.used_at = now
    if payload.purpose == "verify_email":
        user.is_email_verified = True
    _audit(db, "OTP_VERIFIED", "success", user_id=user.id, metadata={"purpose": payload.purpose})
    db.commit()
    return MessageResponse(message="Verification successful.", verified=True)


@router.post("/resend-otp", response_model=MessageResponse, status_code=status.HTTP_202_ACCEPTED)
def resend_otp(payload: ResendOtpRequest, request: Request, db: Session = Depends(get_db)):
    email = _norm_email(str(payload.email))
    ip = get_client_ip(request)
    rate_limiter.check(f"resend_otp:ip:{ip}", max_requests=10, window_seconds=300)
    rate_limiter.check(f"resend_otp:email:{email}", max_requests=5, window_seconds=300)
    generic = MessageResponse(
        message="If this email is eligible, a new 6-digit verification code has been sent."
    )
    row = (
        db.query(AppUser, Profile)
        .join(Profile, Profile.id == AppUser.id)
        .filter(func.lower(func.btrim(AppUser.email)) == email)
        .first()
    )
    if not row:
        return generic
    user, profile = row
    if payload.purpose == "verify_email" and user.is_email_verified:
        return generic
    _issue_otp_and_send(db, user, profile, payload.purpose)
    return generic


@router.post("/login", response_model=AuthTokenResponse)
def login(
    payload: LoginRequest,
    request: Request,
    response: Response,
    db: Session = Depends(get_db),
):
    settings = get_settings()
    now = _utcnow()
    ident = payload.identifier.strip().lower()
    ip = get_client_ip(request)
    rate_limiter.check(f"login:ip:{ip}", max_requests=20, window_seconds=300)
    rate_limiter.check(f"login:id:{ident}", max_requests=10, window_seconds=300)
    is_web = request.headers.get("x-client-type", "").lower() == "web"
    if is_web:
        _validate_origin_if_cookie_client(request)

    row = (
        db.query(AppUser, Profile)
        .join(Profile, Profile.id == AppUser.id)
        .filter(
            (func.lower(func.btrim(AppUser.email)) == ident)
            | (func.lower(func.btrim(AppUser.username)) == ident)
        )
        .with_for_update(of=AppUser)
        .first()
    )
    if not row:
        _audit(db, "LOGIN_FAIL", "failure", metadata={"reason": "unknown_identifier"})
        db.commit()
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid credentials.")

    user, profile = row
    if user.locked_until and user.locked_until > now:
        raise HTTPException(
            status_code=status.HTTP_423_LOCKED,
            detail="Account temporarily locked due to failed login attempts.",
        )
    if user.password_reset_required or not user.password_hash:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="password_setup_required",
        )
    if not verify_password(payload.password, user.password_hash):
        user.failed_login_attempts += 1
        if user.failed_login_attempts >= MAX_FAILED_LOGINS:
            user.locked_until = now + timedelta(minutes=LOCKOUT_MINUTES)
        _audit(db, "LOGIN_FAIL", "failure", user_id=user.id, metadata={"reason": "bad_password"})
        db.commit()
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid credentials.")
    if not profile.is_active:
        _audit(db, "LOGIN_BLOCKED", "blocked", user_id=user.id, metadata={"reason": "suspended"})
        db.commit()
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Your account is suspended.")
    if not user.is_email_verified:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Email verification required.")

    user.failed_login_attempts = 0
    user.locked_until = None
    user.last_login_at = now

    family_id = uuid.uuid4()
    raw_refresh = generate_refresh_token()
    db.add(
        RefreshToken(
            user_id=user.id,
            family_id=family_id,
            token_hash=hash_refresh_token(raw_refresh),
            device_info=payload.device_info,
            expires_at=now + timedelta(days=settings.refresh_token_expire_days),
        )
    )
    _audit(db, "LOGIN_OK", "success", user_id=user.id)
    db.commit()

    access_token = create_access_token(user.id, profile.platform_role, user.token_version)
    veh_no = _get_driver_vehicle_number(db, user.id) if profile.platform_role == "driver" else None
    if is_web:
        _set_auth_cookies(response, raw_refresh, family_id)
        return AuthTokenResponse(
            access_token=access_token,
            expires_in=settings.access_token_expire_minutes * 60,
            refresh_token=None,
            user=_to_user_response(user, profile, vehicle_number=veh_no),
        )
    return AuthTokenResponse(
        access_token=access_token,
        expires_in=settings.access_token_expire_minutes * 60,
        refresh_token=raw_refresh,
        user=_to_user_response(user, profile, vehicle_number=veh_no),
    )


@router.post("/refresh", response_model=AuthTokenResponse)
def refresh_tokens(
    payload: RefreshRequest,
    request: Request,
    response: Response,
    db: Session = Depends(get_db),
):
    settings = get_settings()
    now = _utcnow()
    ip = get_client_ip(request)
    rate_limiter.check(f"refresh:ip:{ip}", max_requests=60, window_seconds=300)
    cookie_token = request.cookies.get(REFRESH_COOKIE)
    using_cookie = bool(cookie_token)
    raw_token = cookie_token or payload.refresh_token

    if not raw_token:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Missing refresh token.")

    token_row = (
        db.query(RefreshToken)
        .filter(RefreshToken.token_hash == hash_refresh_token(raw_token))
        .with_for_update()
        .first()
    )
    if not token_row:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid refresh token.")

    # Reuse detection: if a revoked token is presented again, revoke the entire family!
    if token_row.revoked_at is not None:
        db.query(RefreshToken).filter(
            RefreshToken.family_id == token_row.family_id,
            RefreshToken.revoked_at.is_(None),
        ).update({"revoked_at": now})
        _audit(db, "REFRESH_REUSE", "blocked", user_id=token_row.user_id)
        db.commit()
        _clear_auth_cookies(response)
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Refresh token reuse detected. Please sign in again.",
        )

    if token_row.expires_at < now:
        token_row.revoked_at = now
        db.commit()
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Refresh token expired.")

    if using_cookie:
        _validate_origin_if_cookie_client(request)
        if not verify_csrf_token(
            token_row.family_id,
            request.cookies.get(CSRF_COOKIE, ""),
            request.headers.get("x-csrf-token", ""),
        ):
            raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Invalid CSRF token.")

    row = (
        db.query(AppUser, Profile)
        .join(Profile, Profile.id == AppUser.id)
        .filter(AppUser.id == token_row.user_id)
        .first()
    )
    if not row:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Account not found.")
    user, profile = row
    if not profile.is_active:
        raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Your account is suspended.")

    # Rotate refresh token
    token_row.revoked_at = now
    new_raw = generate_refresh_token()
    db.add(
        RefreshToken(
            user_id=user.id,
            family_id=token_row.family_id,
            token_hash=hash_refresh_token(new_raw),
            device_info=token_row.device_info,
            expires_at=now + timedelta(days=settings.refresh_token_expire_days),
        )
    )
    db.commit()

    access_token = create_access_token(user.id, profile.platform_role, user.token_version)
    veh_no = _get_driver_vehicle_number(db, user.id) if profile.platform_role == "driver" else None
    if using_cookie:
        _set_auth_cookies(response, new_raw, token_row.family_id)
        return AuthTokenResponse(
            access_token=access_token,
            expires_in=settings.access_token_expire_minutes * 60,
            refresh_token=None,
            user=_to_user_response(user, profile, vehicle_number=veh_no),
        )
    return AuthTokenResponse(
        access_token=access_token,
        expires_in=settings.access_token_expire_minutes * 60,
        refresh_token=new_raw,
        user=_to_user_response(user, profile, vehicle_number=veh_no),
    )


@router.post("/logout", response_model=MessageResponse)
def logout(
    payload: LogoutRequest,
    request: Request,
    response: Response,
    db: Session = Depends(get_db),
):
    cookie_token = request.cookies.get(REFRESH_COOKIE)
    raw_token = cookie_token or payload.refresh_token
    if raw_token:
        token_row = (
            db.query(RefreshToken)
            .filter(RefreshToken.token_hash == hash_refresh_token(raw_token))
            .first()
        )
        if token_row and token_row.revoked_at is None:
            token_row.revoked_at = _utcnow()
            _audit(db, "LOGOUT", "success", user_id=token_row.user_id)
            db.commit()
    _clear_auth_cookies(response)
    return MessageResponse(message="Signed out.")


@router.post("/forgot-password", response_model=MessageResponse, status_code=status.HTTP_202_ACCEPTED)
def forgot_password(payload: ForgotPasswordRequest, request: Request, db: Session = Depends(get_db)):
    email = _norm_email(str(payload.email))
    ip = get_client_ip(request)
    rate_limiter.check(f"forgot_password:ip:{ip}", max_requests=10, window_seconds=300)
    rate_limiter.check(f"forgot_password:email:{email}", max_requests=5, window_seconds=300)
    generic = MessageResponse(
        message="If an account matches this email, a 6-digit password reset code has been sent."
    )
    row = (
        db.query(AppUser, Profile)
        .join(Profile, Profile.id == AppUser.id)
        .filter(func.lower(func.btrim(AppUser.email)) == email)
        .first()
    )
    if not row:
        return generic
    user, profile = row
    _issue_otp_and_send(db, user, profile, "reset_password")
    return generic


@router.post("/reset-password", response_model=MessageResponse)
def reset_password(payload: ResetPasswordRequest, request: Request, db: Session = Depends(get_db)):
    email = _norm_email(str(payload.email))
    ip = get_client_ip(request)
    rate_limiter.check(f"reset_password:ip:{ip}", max_requests=15, window_seconds=300)
    rate_limiter.check(f"reset_password:email:{email}", max_requests=10, window_seconds=300)
    settings = get_settings()
    now = _utcnow()

    user = (
        db.query(AppUser)
        .filter(func.lower(func.btrim(AppUser.email)) == email)
        .with_for_update()
        .first()
    )
    if not user:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid or expired OTP.")

    otp_row = (
        db.query(EmailOtp)
        .filter(
            EmailOtp.user_id == user.id,
            EmailOtp.purpose == "reset_password",
            EmailOtp.used_at.is_(None),
        )
        .order_by(EmailOtp.created_at.desc())
        .with_for_update()
        .first()
    )
    if not otp_row or otp_row.expires_at < now:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid or expired OTP.")
    if otp_row.attempts >= settings.otp_max_attempts:
        raise HTTPException(
            status_code=status.HTTP_429_TOO_MANY_REQUESTS,
            detail="Too many invalid OTP attempts. Please request a new code.",
        )
    if not verify_otp_hash(user.id, "reset_password", payload.otp, otp_row.otp_hash):
        otp_row.attempts += 1
        db.commit()
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Invalid or expired OTP.")

    otp_row.used_at = now
    user.password_hash = hash_password(payload.new_password)
    user.is_email_verified = True
    user.password_reset_required = False
    user.failed_login_attempts = 0
    user.locked_until = None
    user.token_version += 1  # Immediately invalidates all existing access JWTs!

    db.query(RefreshToken).filter(
        RefreshToken.user_id == user.id,
        RefreshToken.revoked_at.is_(None),
    ).update({"revoked_at": now})

    _audit(db, "PASSWORD_RESET", "success", user_id=user.id)
    db.commit()
    return MessageResponse(message="Password updated successfully. Please sign in.")


@router.get("/me", response_model=UserProfileResponse)
def get_me(user: AuthenticatedUser = Depends(get_current_user), db: Session = Depends(get_db)):
    veh_no = _get_driver_vehicle_number(db, user.id) if user.role == "driver" else None
    return UserProfileResponse(
        id=user.id,
        email=user.email,
        full_name=user.full_name,
        phone=user.phone,
        role=user.role,
        preferred_language=user.preferred_language,
        is_active=user.is_active,
        is_email_verified=user.is_email_verified,
        vehicle_number=veh_no,
    )


@router.get("/sessions", response_model=list[SessionItemResponse])
def list_sessions(
    user: AuthenticatedUser = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    rows = (
        db.query(RefreshToken)
        .filter(
            RefreshToken.user_id == user.id,
            RefreshToken.revoked_at.is_(None),
            RefreshToken.expires_at > _utcnow(),
        )
        .order_by(RefreshToken.created_at.desc())
        .all()
    )
    return [
        SessionItemResponse(
            id=r.id,
            device_info=r.device_info,
            created_at=r.created_at,
            expires_at=r.expires_at,
        )
        for r in rows
    ]


@router.delete("/sessions/{session_id}", response_model=MessageResponse)
def revoke_session(
    session_id: uuid.UUID,
    user: AuthenticatedUser = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    row = (
        db.query(RefreshToken)
        .filter(RefreshToken.id == session_id, RefreshToken.user_id == user.id)
        .first()
    )
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Session not found.")
    row.revoked_at = _utcnow()
    db.commit()
    return MessageResponse(message="Session revoked.")
