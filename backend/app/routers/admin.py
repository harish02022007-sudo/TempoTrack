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


@router.get("/full-overview")
def admin_full_overview(
    start_date: date = Query(default_factory=lambda: date.today().replace(day=1)),
    end_date: date = Query(default_factory=date.today),
    admin: AuthenticatedUser = Depends(require_role("main_admin")),
    db: Session = Depends(get_db),
):
    """Complete real-time platform command-center payload for Main Admin (read-only)."""
    if end_date < start_date:
        raise HTTPException(status_code=400, detail="end_date must be on or after start_date.")

    def _rows(sql: str, params: dict | None = None) -> list[dict]:
        return [dict(r) for r in db.execute(text(sql), params or {}).mappings().all()]

    agg_row = db.execute(
        text("SELECT * FROM public.get_v1_admin_overview(:s, :e)"),
        {"s": start_date, "e": end_date},
    ).mappings().first()
    summary = dict(agg_row) if agg_row else {}

    extra_row = db.execute(
        text(
            """
            SELECT
              (SELECT COUNT(*) FROM public.trips WHERE deleted_at IS NULL AND status = 'Planned' AND trip_date BETWEEN :s AND :e) AS planned_trips,
              (SELECT COUNT(*) FROM public.trips WHERE deleted_at IS NULL AND status = 'In Progress' AND trip_date BETWEEN :s AND :e) AS in_progress_trips,
              (SELECT COUNT(*) FROM public.trips WHERE deleted_at IS NULL AND status = 'Cancelled' AND trip_date BETWEEN :s AND :e) AS cancelled_trips,
              (SELECT COUNT(*) FROM public.customers WHERE deleted_at IS NULL) AS total_customers,
              (SELECT COUNT(*) FROM public.app_users WHERE is_email_verified = FALSE) AS unverified_users,
              (SELECT COUNT(*) FROM public.refresh_tokens WHERE revoked_at IS NULL AND expires_at > NOW()) AS active_sessions
            """
        ),
        {"s": start_date, "e": end_date},
    ).mappings().first()
    if extra_row:
        summary.update(dict(extra_row))

    drivers = _rows(
        """
        SELECT
          p.id,
          p.full_name,
          p.phone,
          p.preferred_language,
          p.is_active,
          p.created_at,
          a.email,
          COALESCE(a.is_email_verified, FALSE) AS is_email_verified,
          COALESCE(a.password_reset_required, FALSE) AS password_reset_required,
          a.last_login_at,
          (SELECT COUNT(*) FROM public.vehicles v WHERE v.owner_user_id = p.id AND v.deleted_at IS NULL) AS vehicle_count,
          (SELECT COUNT(*) FROM public.trips t WHERE t.driver_id = p.id AND t.deleted_at IS NULL AND t.trip_date BETWEEN :s AND :e) AS trip_count,
          (SELECT COALESCE(SUM(t.total_revenue), 0) FROM public.trips t WHERE t.driver_id = p.id AND t.deleted_at IS NULL AND t.status = 'Completed' AND t.trip_date BETWEEN :s AND :e) AS revenue_earned,
          (SELECT COALESCE(SUM(pay.amount), 0) FROM public.payments pay WHERE pay.created_by = p.id AND pay.deleted_at IS NULL AND pay.payment_date BETWEEN :s AND :e) AS payments_collected
        FROM public.profiles p
        LEFT JOIN public.app_users a ON a.id = p.id
        WHERE p.platform_role = 'driver'
        ORDER BY p.created_at DESC
        """,
        {"s": start_date, "e": end_date},
    )

    trips = _rows(
        """
        SELECT
          t.id, t.trip_code, t.trip_date, t.trip_category,
          t.pickup_location_type, t.pickup_location_name,
          t.destination_location_type, t.destination_location_name,
          t.distance_km, t.total_revenue, t.status,
          COALESCE(p.full_name, 'Driver') AS driver_name
        FROM public.trips t
        LEFT JOIN public.profiles p ON p.id = t.driver_id
        WHERE t.deleted_at IS NULL
          AND t.trip_date BETWEEN :s AND :e
        ORDER BY t.trip_date DESC, t.created_at DESC
        LIMIT 100
        """,
        {"s": start_date, "e": end_date},
    )

    payments = _rows(
        """
        SELECT
          pay.id, pay.payment_date, pay.amount, pay.payment_method, pay.reference_no,
          COALESCE(t.trip_code, '—') AS trip_code,
          COALESCE(p.full_name, 'Driver') AS driver_name
        FROM public.payments pay
        LEFT JOIN public.trips t ON t.id = pay.trip_id
        LEFT JOIN public.profiles p ON p.id = pay.created_by
        WHERE pay.deleted_at IS NULL
          AND pay.payment_date BETWEEN :s AND :e
        ORDER BY pay.payment_date DESC, pay.created_at DESC
        LIMIT 100
        """,
        {"s": start_date, "e": end_date},
    )

    fuel_records = _rows(
        """
        SELECT
          f.id, f.purchase_date, f.fuel_station, f.litres, f.price_per_litre, f.total_amount, f.payment_method,
          COALESCE(p.full_name, 'Driver') AS driver_name
        FROM public.fuel_records f
        LEFT JOIN public.profiles p ON p.id = f.created_by
        WHERE f.deleted_at IS NULL
          AND f.purchase_date BETWEEN :s AND :e
        ORDER BY f.purchase_date DESC
        LIMIT 50
        """,
        {"s": start_date, "e": end_date},
    )

    expenses = _rows(
        """
        SELECT
          e.id, e.expense_date, e.category, e.description, e.vendor, e.amount, e.payment_method,
          COALESCE(p.full_name, 'Driver') AS driver_name
        FROM public.expenses e
        LEFT JOIN public.profiles p ON p.id = e.created_by
        WHERE e.deleted_at IS NULL
          AND e.expense_date BETWEEN :s AND :e
        ORDER BY e.expense_date DESC
        LIMIT 50
        """,
        {"s": start_date, "e": end_date},
    )

    sessions = _rows(
        """
        SELECT
          rt.id, rt.device_info, rt.created_at, rt.expires_at,
          a.email, COALESCE(p.full_name, 'User') AS user_name, p.platform_role
        FROM public.refresh_tokens rt
        JOIN public.app_users a ON a.id = rt.user_id
        JOIN public.profiles p ON p.id = rt.user_id
        WHERE rt.revoked_at IS NULL AND rt.expires_at > NOW()
        ORDER BY rt.created_at DESC
        LIMIT 50
        """
    )

    audit_logs = _rows(
        """
        SELECT
          l.id, l.event_type, l.event_status, l.metadata, l.created_at,
          COALESCE(a.email, 'system') AS email,
          COALESCE(p.full_name, 'System') AS user_name
        FROM public.auth_audit_logs l
        LEFT JOIN public.app_users a ON a.id = l.user_id
        LEFT JOIN public.profiles p ON p.id = l.user_id
        ORDER BY l.created_at DESC
        LIMIT 100
        """
    )

    return {
        "fetched_at": datetime.now(timezone.utc).isoformat(),
        "date_range": {"start_date": start_date.isoformat(), "end_date": end_date.isoformat()},
        "summary": summary,
        "drivers": drivers,
        "trips": trips,
        "payments": payments,
        "fuel_records": fuel_records,
        "expenses": expenses,
        "sessions": sessions,
        "audit_logs": audit_logs,
    }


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


@router.get("/drivers/{driver_id}/profile")
def get_driver_profile(
    driver_id: uuid.UUID,
    admin: AuthenticatedUser = Depends(require_role("main_admin")),
    db: Session = Depends(get_db),
):
    """Complete read-only profile & history for a single driver."""
    uid = str(driver_id)

    def _rows(sql: str, params: dict) -> list[dict]:
        return [dict(r) for r in db.execute(text(sql), params).mappings().all()]

    profile = db.execute(
        text(
            """
            SELECT p.id, p.full_name, p.phone, p.preferred_language, p.platform_role,
                   p.is_active, p.created_at,
                   a.email, COALESCE(a.is_email_verified, FALSE) AS is_email_verified,
                   COALESCE(a.password_reset_required, FALSE) AS password_reset_required,
                   a.last_login_at
              FROM public.profiles p
              LEFT JOIN public.app_users a ON a.id = p.id
             WHERE p.id = :uid AND p.platform_role = 'driver'
            """
        ),
        {"uid": uid},
    ).mappings().first()

    if not profile:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Driver not found.")

    stats = db.execute(
        text(
            """
            SELECT
              (SELECT COUNT(*) FROM public.vehicles WHERE owner_user_id = :uid AND deleted_at IS NULL) AS vehicle_count,
              (SELECT COUNT(*) FROM public.customers WHERE owner_user_id = :uid AND deleted_at IS NULL) AS customer_count,
              (SELECT COUNT(*) FROM public.trips WHERE driver_id = :uid AND deleted_at IS NULL) AS total_trips,
              (SELECT COUNT(*) FROM public.trips WHERE driver_id = :uid AND deleted_at IS NULL AND status = 'Completed') AS completed_trips,
              (SELECT COUNT(*) FROM public.trips WHERE driver_id = :uid AND deleted_at IS NULL AND status = 'Cancelled') AS cancelled_trips,
              (SELECT COALESCE(SUM(distance_km), 0) FROM public.trips WHERE driver_id = :uid AND deleted_at IS NULL AND status = 'Completed') AS total_distance_km,
              (SELECT COALESCE(SUM(total_revenue), 0) FROM public.trips WHERE driver_id = :uid AND deleted_at IS NULL AND status = 'Completed') AS revenue_earned,
              (SELECT COALESCE(SUM(amount), 0) FROM public.payments WHERE created_by = :uid AND deleted_at IS NULL) AS payments_collected,
              (SELECT COALESCE(SUM(total_amount), 0) FROM public.fuel_records WHERE created_by = :uid AND deleted_at IS NULL) AS diesel_expenses,
              (SELECT COALESCE(SUM(amount), 0) FROM public.expenses WHERE created_by = :uid AND deleted_at IS NULL) AS other_expenses
            """
        ),
        {"uid": uid},
    ).mappings().first()

    summary = dict(stats) if stats else {}
    rev = float(summary.get("revenue_earned") or 0)
    paid = float(summary.get("payments_collected") or 0)
    total_exp = float(summary.get("diesel_expenses") or 0) + float(summary.get("other_expenses") or 0)
    summary["total_expenses"] = total_exp
    summary["outstanding_balance"] = max(0.0, rev - paid)
    summary["net_profit"] = rev - total_exp

    return {
        "driver": dict(profile),
        "summary": summary,
        "vehicles": _rows(
            "SELECT id, registration_no, vehicle_name, fuel_type, is_active, created_at FROM public.vehicles WHERE owner_user_id = :uid AND deleted_at IS NULL ORDER BY created_at DESC",
            {"uid": uid},
        ),
        "customers": _rows(
            "SELECT id, customer_type, customer_name, phone, address, created_at FROM public.customers WHERE owner_user_id = :uid AND deleted_at IS NULL ORDER BY created_at DESC",
            {"uid": uid},
        ),
        "trips": _rows(
            """
            SELECT id, trip_code, trip_date, trip_category,
                   pickup_location_type, pickup_location_name,
                   destination_location_type, destination_location_name,
                   distance_km, total_revenue, status
              FROM public.trips
             WHERE driver_id = :uid AND deleted_at IS NULL
             ORDER BY trip_date DESC, created_at DESC
             LIMIT 100
            """,
            {"uid": uid},
        ),
        "payments": _rows(
            """
            SELECT pay.id, pay.payment_date, pay.amount, pay.payment_method, pay.reference_no,
                   COALESCE(t.trip_code, '—') AS trip_code
              FROM public.payments pay
              LEFT JOIN public.trips t ON t.id = pay.trip_id
             WHERE pay.created_by = :uid AND pay.deleted_at IS NULL
             ORDER BY pay.payment_date DESC
             LIMIT 100
            """,
            {"uid": uid},
        ),
        "fuel_records": _rows(
            "SELECT id, purchase_date, fuel_station, litres, price_per_litre, total_amount, payment_method FROM public.fuel_records WHERE created_by = :uid AND deleted_at IS NULL ORDER BY purchase_date DESC LIMIT 50",
            {"uid": uid},
        ),
        "expenses": _rows(
            "SELECT id, expense_date, category, description, vendor, amount, payment_method FROM public.expenses WHERE created_by = :uid AND deleted_at IS NULL ORDER BY expense_date DESC LIMIT 50",
            {"uid": uid},
        ),
        "sessions": _rows(
            "SELECT id, device_info, created_at, expires_at FROM public.refresh_tokens WHERE user_id = :uid AND revoked_at IS NULL AND expires_at > NOW() ORDER BY created_at DESC",
            {"uid": uid},
        ),
        "audit_logs": _rows(
            "SELECT id, event_type, event_status, metadata, created_at FROM public.auth_audit_logs WHERE user_id = :uid ORDER BY created_at DESC LIMIT 50",
            {"uid": uid},
        ),
    }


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


@router.get("/platform-monitoring")
def admin_platform_monitoring(
    admin: AuthenticatedUser = Depends(require_role("main_admin")),
    db: Session = Depends(get_db),
):
    """Real-time PostgreSQL data for all 4 Platform Monitoring pages."""

    def _rows(sql: str) -> list[dict]:
        return [dict(r) for r in db.execute(text(sql)).mappings().all()]

    activity = _rows(
        """
        SELECT l.id, l.event_type, l.event_status, l.metadata, l.created_at,
               COALESCE(a.email, 'system') AS email,
               COALESCE(p.full_name, 'System') AS user_name,
               COALESCE(p.platform_role, 'system') AS role
          FROM public.auth_audit_logs l
          LEFT JOIN public.app_users a ON a.id = l.user_id
          LEFT JOIN public.profiles p ON p.id = l.user_id
         ORDER BY l.created_at DESC
         LIMIT 150
        """
    )

    sessions = _rows(
        """
        SELECT rt.id, rt.device_info, rt.created_at, rt.expires_at, rt.revoked_at,
               (rt.revoked_at IS NULL AND rt.expires_at > NOW()) AS is_active,
               a.email,
               COALESCE(p.full_name, 'User') AS user_name,
               p.platform_role
          FROM public.refresh_tokens rt
          JOIN public.app_users a ON a.id = rt.user_id
          JOIN public.profiles p ON p.id = rt.user_id
         ORDER BY rt.created_at DESC
         LIMIT 100
        """
    )

    audit_logs = _rows(
        """
        SELECT al.id, al.entity_type, al.entity_id, al.action, al.created_at,
               COALESCE(p.full_name, 'System') AS actor_name,
               al.new_data
          FROM public.audit_logs al
          LEFT JOIN public.profiles p ON p.id = al.actor_id
         ORDER BY al.created_at DESC
         LIMIT 150
        """
    )

    sync_logs = _rows(
        """
        SELECT sl.id, sl.entity_type, sl.operation, sl.status, sl.retry_count,
               sl.error_message, sl.synced_at AS created_at,
               COALESCE(p.full_name, 'Driver') AS driver_name
          FROM public.sync_logs sl
          LEFT JOIN public.profiles p ON p.id = sl.driver_id
         ORDER BY sl.synced_at DESC
         LIMIT 100
        """
    )

    return {
        "activity": activity,
        "sessions": sessions,
        "audit_logs": audit_logs,
        "sync_logs": sync_logs,
    }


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


class FeedbackAdminUpdateRequest(BaseModel):
    status: str = Field(pattern=r"^(open|reviewed|resolved)$")
    admin_reply: str | None = Field(default=None, max_length=1000)


@router.get("/feedback")
def list_all_driver_feedback(
    admin: AuthenticatedUser = Depends(require_role("main_admin")),
    db: Session = Depends(get_db),
):
    rows = db.execute(
        text(
            """
            SELECT f.id, f.driver_id, f.feedback_type, f.rating, f.subject, f.message,
                   f.status, f.admin_reply, f.created_at, f.updated_at,
                   COALESCE(p.full_name, 'Driver') AS driver_name,
                   COALESCE(a.email, '') AS driver_email,
                   p.phone AS driver_phone
              FROM public.driver_feedback f
              LEFT JOIN public.profiles p ON p.id = f.driver_id
              LEFT JOIN public.app_users a ON a.id = f.driver_id
             ORDER BY f.created_at DESC
             LIMIT 200
            """
        )
    ).mappings().all()
    return [dict(r) for r in rows]


@router.patch("/feedback/{feedback_id}")
def update_driver_feedback(
    feedback_id: uuid.UUID,
    payload: FeedbackAdminUpdateRequest,
    admin: AuthenticatedUser = Depends(require_role("main_admin")),
    db: Session = Depends(get_db),
):
    row = db.execute(
        text(
            """
            UPDATE public.driver_feedback
               SET status = :status,
                   admin_reply = :reply
             WHERE id = :fid
         RETURNING id, status, admin_reply, updated_at
            """
        ),
        {
            "fid": str(feedback_id),
            "status": payload.status,
            "reply": (payload.admin_reply or "").strip() or None,
        },
    ).mappings().first()
    if not row:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Feedback not found.")
    db.commit()
    return dict(row)
