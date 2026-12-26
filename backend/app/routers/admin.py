from __future__ import annotations

import uuid
from datetime import date, datetime, timezone

from fastapi import APIRouter, Depends, HTTPException, Query, status
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.dependencies import AuthenticatedUser, require_role
from app.models.auth import AppUser, AuthAuditLog, Profile, RefreshToken

router = APIRouter(prefix="/admin", tags=["Admin"])


class DriverStatusRequest(BaseModel):
    is_active: bool
    reason: str | None = Field(default=None, max_length=250)


@router.get("/overview")
def admin_overview(
    start_date: date = Query(default_factory=lambda: date.today().replace(day=1)),
    end_date: date = Query(default_factory=date.today),
    admin: AuthenticatedUser = Depends(require_role("main_admin")),
    db: Session = Depends(get_db),
):
    if end_date < start_date:
        raise HTTPException(status_code=400, detail="end_date must be on or after start_date.")
    row = db.execute(
        text("SELECT * FROM public.get_v1_admin_overview(:s, :e)"),
        {"s": start_date, "e": end_date},
    ).mappings().first()
    return dict(row) if row else {}


@router.get("/drivers")
def list_drivers(
    admin: AuthenticatedUser = Depends(require_role("main_admin")),
    db: Session = Depends(get_db),
):
    rows = db.execute(
        text(
            """
            SELECT p.id, p.full_name, p.phone, p.preferred_language, p.is_active,
                   p.created_at, a.email, a.is_email_verified, a.last_login_at
              FROM public.profiles p
              LEFT JOIN public.app_users a ON a.id = p.id
             WHERE p.platform_role = 'driver'
             ORDER BY p.created_at DESC
            """
        )
    ).mappings().all()
    return [dict(r) for r in rows]


@router.patch("/drivers/{driver_id}/status")
def set_driver_status(
    driver_id: uuid.UUID,
    payload: DriverStatusRequest,
    admin: AuthenticatedUser = Depends(require_role("main_admin")),
    db: Session = Depends(get_db),
):
    profile = db.query(Profile).filter(Profile.id == driver_id, Profile.platform_role == "driver").first()
    if not profile:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Driver not found.")

    prev = profile.is_active
    profile.is_active = payload.is_active

    # Instant suspension: increment token_version + revoke ALL active refresh tokens.
    app_user = db.query(AppUser).filter(AppUser.id == driver_id).first()
    if app_user and not payload.is_active:
        app_user.token_version += 1
        db.query(RefreshToken).filter(
            RefreshToken.user_id == driver_id,
            RefreshToken.revoked_at.is_(None),
        ).update({"revoked_at": datetime.now(timezone.utc)})

    db.add(
        AuthAuditLog(
            user_id=driver_id,
            event_type="ADMIN_STATUS_CHANGE",
            event_status="success",
            metadata_={
                "admin_id": str(admin.id),
                "previous_active": prev,
                "new_active": payload.is_active,
                "reason": payload.reason,
            },
        )
    )
    db.commit()
    return {"driver_id": str(driver_id), "is_active": profile.is_active}


@router.get("/trips")
def list_all_trips(
    limit: int = Query(default=100, ge=1, le=500),
    offset: int = Query(default=0, ge=0),
    admin: AuthenticatedUser = Depends(require_role("main_admin")),
    db: Session = Depends(get_db),
):
    rows = db.execute(
        text(
            """
            SELECT id, driver_id, trip_code, trip_date, trip_category,
                   pickup_location_type, pickup_location_name,
                   destination_location_type, destination_location_name,
                   distance_km, total_revenue, status
              FROM public.trips
             WHERE deleted_at IS NULL
             ORDER BY trip_date DESC
             LIMIT :lim OFFSET :off
            """
        ),
        {"lim": limit, "off": offset},
    ).mappings().all()
    return [dict(r) for r in rows]


@router.get("/payments")
def list_all_payments(
    limit: int = Query(default=100, ge=1, le=500),
    offset: int = Query(default=0, ge=0),
    admin: AuthenticatedUser = Depends(require_role("main_admin")),
    db: Session = Depends(get_db),
):
    rows = db.execute(
        text(
            """
            SELECT id, trip_id, payment_date, amount, payment_method, reference_no
              FROM public.payments
             WHERE deleted_at IS NULL
             ORDER BY payment_date DESC
             LIMIT :lim OFFSET :off
            """
        ),
        {"lim": limit, "off": offset},
    ).mappings().all()
    return [dict(r) for r in rows]


@router.get("/auth-audit-logs")
def list_auth_audit_logs(
    limit: int = Query(default=100, ge=1, le=500),
    admin: AuthenticatedUser = Depends(require_role("main_admin")),
    db: Session = Depends(get_db),
):
    rows = (
        db.query(AuthAuditLog)
        .order_by(AuthAuditLog.created_at.desc())
        .limit(limit)
        .all()
    )
    return [
        {
            "id": str(r.id),
            "user_id": str(r.user_id) if r.user_id else None,
            "event_type": r.event_type,
            "event_status": r.event_status,
            "metadata": r.metadata_,
            "created_at": r.created_at.isoformat(),
        }
        for r in rows
    ]
