from __future__ import annotations

import json
import uuid
from typing import Any, Literal

from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.dependencies import AuthenticatedUser, require_role

router = APIRouter(prefix="/driver", tags=["Driver"])


def _ensure_driver_business_id(db: Session, user: AuthenticatedUser) -> uuid.UUID:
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
        {"uid": str(user.id)},
    ).fetchone()
    if row:
        return row[0]

    biz_name = (user.full_name.strip() or "Driver") + " Transport"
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
        {"bid": str(biz_id), "uid": str(user.id)},
    )
    db.commit()
    return biz_id


class UpsertPayload(BaseModel):
    entity_type: Literal["company", "customer", "trip", "payment", "fuel_record", "expense"]
    data: dict[str, Any] = Field(default_factory=dict)


@router.get("/workspace")
def get_workspace(
    user: AuthenticatedUser = Depends(require_role("driver")),
    db: Session = Depends(get_db),
):
    biz_id = _ensure_driver_business_id(db, user)
    return {"business_id": str(biz_id), "driver_id": str(user.id)}


@router.get("/sync/all")
def fetch_all_driver_records(
    user: AuthenticatedUser = Depends(require_role("driver")),
    db: Session = Depends(get_db),
):
    biz_id = str(_ensure_driver_business_id(db, user))
    uid = str(user.id)

    def _rows(sql: str, params: dict[str, Any]) -> list[dict[str, Any]]:
        res = db.execute(text(sql), params).mappings().all()
        return [dict(r) for r in res]

    return {
        "companies": _rows(
            "SELECT id, name, contact_person, phone, location, version FROM public.companies WHERE business_id = :bid AND deleted_at IS NULL",
            {"bid": biz_id},
        ),
        "customers": _rows(
            "SELECT id, customer_type, customer_name, phone, address, notes, deleted_at FROM public.customers WHERE owner_user_id = :uid",
            {"uid": uid},
        ),
        "trips": _rows(
            """
            SELECT id, trip_code, trip_date, start_time, planned_at, trip_category,
                   pickup_company_id, pickup_location_type, pickup_customer_id,
                   pickup_location_name, pickup_location, pickup_address,
                   pickup_contact_name, pickup_phone,
                   destination_company_id, destination_location_type, destination_customer_id,
                   destination_location_name, destination_location, destination_address,
                   destination_contact_name, destination_phone,
                   distance_km, base_charge, additional_charge, total_revenue,
                   status, notes, version, updated_at, deleted_at
              FROM public.trips
             WHERE business_id = :bid
             ORDER BY trip_date DESC, created_at DESC, trip_code DESC
            """,
            {"bid": biz_id},
        ),
        "trip_items": _rows(
            "SELECT id, trip_id, item_name, quantity, unit FROM public.trip_items WHERE business_id = :bid AND deleted_at IS NULL",
            {"bid": biz_id},
        ),
        "payments": _rows(
            "SELECT id, trip_id, company_id, payment_date, amount, payment_method, reference_no FROM public.payments WHERE business_id = :bid AND deleted_at IS NULL",
            {"bid": biz_id},
        ),
        "fuel_records": _rows(
            "SELECT id, purchase_date, fuel_station, litres, price_per_litre, total_amount, odometer_reading, payment_method FROM public.fuel_records WHERE business_id = :bid AND deleted_at IS NULL",
            {"bid": biz_id},
        ),
        "expenses": _rows(
            "SELECT id, expense_date, category, description, vendor, amount, payment_method FROM public.expenses WHERE business_id = :bid AND deleted_at IS NULL",
            {"bid": biz_id},
        ),
    }


@router.post("/sync/upsert")
def upsert_driver_record(
    payload: UpsertPayload,
    user: AuthenticatedUser = Depends(require_role("driver")),
    db: Session = Depends(get_db),
):
    biz_id = str(_ensure_driver_business_id(db, user))
    uid = str(user.id)
    d = payload.data
    rec_id = d.get("id")
    if not rec_id:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Record id (UUID) is required.")

    et = payload.entity_type
    if et == "company":
        db.execute(
            text(
                """
                INSERT INTO public.companies (id, business_id, name, contact_person, phone, location, created_by, updated_by)
                VALUES (:id, :bid, :name, :contact_person, :phone, :location, :uid, :uid)
                ON CONFLICT (id) DO UPDATE SET
                  name = EXCLUDED.name,
                  contact_person = EXCLUDED.contact_person,
                  phone = EXCLUDED.phone,
                  location = EXCLUDED.location,
                  updated_by = :uid
                WHERE public.companies.business_id = :bid
                """
            ),
            {
                "id": rec_id,
                "bid": biz_id,
                "uid": uid,
                "name": d.get("name"),
                "contact_person": d.get("contact_person"),
                "phone": d.get("phone"),
                "location": d.get("location"),
            },
        )
    elif et == "customer":
        db.execute(
            text(
                """
                INSERT INTO public.customers (id, owner_user_id, customer_type, customer_name, phone, address, notes, deleted_at)
                VALUES (:id, :uid, :ctype, :cname, :phone, :address, :notes, :deleted_at)
                ON CONFLICT (id) DO UPDATE SET
                  customer_type = EXCLUDED.customer_type,
                  customer_name = EXCLUDED.customer_name,
                  phone = EXCLUDED.phone,
                  address = EXCLUDED.address,
                  notes = EXCLUDED.notes,
                  deleted_at = EXCLUDED.deleted_at
                WHERE public.customers.owner_user_id = :uid
                """
            ),
            {
                "id": rec_id,
                "uid": uid,
                "ctype": d.get("customer_type", "individual"),
                "cname": d.get("customer_name"),
                "phone": d.get("phone"),
                "address": d.get("address"),
                "notes": d.get("notes"),
                "deleted_at": d.get("deleted_at"),
            },
        )
    elif et == "trip":
        db.execute(
            text(
                """
                INSERT INTO public.trips (
                  id, business_id, driver_id, trip_code, trip_date, start_time, planned_at, trip_category,
                  pickup_company_id, pickup_location_type, pickup_customer_id,
                  pickup_location_name, pickup_location, pickup_address,
                  pickup_contact_name, pickup_phone,
                  destination_company_id, destination_location_type, destination_customer_id,
                  destination_location_name, destination_location, destination_address,
                  destination_contact_name, destination_phone,
                  distance_km, base_charge, additional_charge, total_revenue,
                  status, notes, created_by, updated_by, deleted_at
                ) VALUES (
                  :id, :bid, :uid, :trip_code, :trip_date, :start_time, :planned_at, :trip_category,
                  NULL, :pickup_location_type, :pickup_customer_id,
                  :pickup_location_name, :pickup_location, :pickup_address,
                  :pickup_contact_name, :pickup_phone,
                  NULL, :destination_location_type, :destination_customer_id,
                  :destination_location_name, :destination_location, :destination_address,
                  :destination_contact_name, :destination_phone,
                  :distance_km, :base_charge, :additional_charge, :total_revenue,
                  :status, :notes, :uid, :uid, :deleted_at
                )
                ON CONFLICT (id) DO UPDATE SET
                  trip_date = EXCLUDED.trip_date,
                  start_time = EXCLUDED.start_time,
                  planned_at = EXCLUDED.planned_at,
                  trip_category = EXCLUDED.trip_category,
                  pickup_location_type = EXCLUDED.pickup_location_type,
                  pickup_location_name = EXCLUDED.pickup_location_name,
                  pickup_address = EXCLUDED.pickup_address,
                  destination_location_type = EXCLUDED.destination_location_type,
                  destination_location_name = EXCLUDED.destination_location_name,
                  destination_address = EXCLUDED.destination_address,
                  distance_km = EXCLUDED.distance_km,
                  base_charge = EXCLUDED.base_charge,
                  additional_charge = EXCLUDED.additional_charge,
                  total_revenue = EXCLUDED.total_revenue,
                  status = EXCLUDED.status,
                  notes = EXCLUDED.notes,
                  updated_by = :uid,
                  deleted_at = EXCLUDED.deleted_at
                WHERE public.trips.business_id = :bid
                """
            ),
            {
                "id": rec_id,
                "bid": biz_id,
                "uid": uid,
                "trip_code": d.get("trip_code"),
                "trip_date": d.get("trip_date"),
                "start_time": d.get("start_time"),
                "planned_at": d.get("planned_at"),
                "trip_category": d.get("trip_category", "Industrial Goods Transport"),
                "pickup_location_type": d.get("pickup_location_type", "company"),
                "pickup_customer_id": d.get("pickup_customer_id"),
                "pickup_location_name": d.get("pickup_location_name"),
                "pickup_location": d.get("pickup_location") or d.get("pickup_address"),
                "pickup_address": d.get("pickup_address"),
                "pickup_contact_name": d.get("pickup_contact_name"),
                "pickup_phone": d.get("pickup_phone"),
                "destination_location_type": d.get("destination_location_type", "company"),
                "destination_customer_id": d.get("destination_customer_id"),
                "destination_location_name": d.get("destination_location_name"),
                "destination_location": d.get("destination_location") or d.get("destination_address"),
                "destination_address": d.get("destination_address"),
                "destination_contact_name": d.get("destination_contact_name"),
                "destination_phone": d.get("destination_phone"),
                "distance_km": d.get("distance_km", 0),
                "base_charge": d.get("base_charge", 0),
                "additional_charge": d.get("additional_charge", 0),
                "total_revenue": d.get("total_revenue", 0),
                "status": d.get("status", "Completed"),
                "notes": d.get("notes"),
                "deleted_at": d.get("deleted_at"),
            },
        )
        for item in d.get("items") or []:
            db.execute(
                text(
                    """
                    INSERT INTO public.trip_items (id, trip_id, business_id, item_name, quantity, unit)
                    VALUES (:id, :trip_id, :bid, :item_name, :quantity, :unit)
                    ON CONFLICT (id) DO UPDATE SET
                      item_name = EXCLUDED.item_name,
                      quantity = EXCLUDED.quantity,
                      unit = EXCLUDED.unit
                    WHERE public.trip_items.business_id = :bid
                    """
                ),
                {
                    "id": item["id"],
                    "trip_id": rec_id,
                    "bid": biz_id,
                    "item_name": item["item_name"],
                    "quantity": item["quantity"],
                    "unit": item.get("unit", "kg"),
                },
            )
    elif et == "payment":
        db.execute(
            text(
                """
                INSERT INTO public.payments (id, business_id, trip_id, company_id, payment_date, amount, payment_method, reference_no, created_by, updated_by)
                VALUES (:id, :bid, :trip_id, NULL, :payment_date, :amount, :payment_method, :reference_no, :uid, :uid)
                ON CONFLICT (id) DO UPDATE SET
                  amount = EXCLUDED.amount,
                  payment_method = EXCLUDED.payment_method,
                  reference_no = EXCLUDED.reference_no,
                  updated_by = :uid
                WHERE public.payments.business_id = :bid
                """
            ),
            {
                "id": rec_id,
                "bid": biz_id,
                "uid": uid,
                "trip_id": d.get("trip_id"),
                "payment_date": d.get("payment_date"),
                "amount": d.get("amount"),
                "payment_method": d.get("payment_method", "Cash"),
                "reference_no": d.get("reference_no"),
            },
        )
    elif et == "fuel_record":
        db.execute(
            text(
                """
                INSERT INTO public.fuel_records (id, business_id, purchase_date, fuel_station, litres, price_per_litre, total_amount, odometer_reading, payment_method, created_by, updated_by)
                VALUES (:id, :bid, :purchase_date, :fuel_station, :litres, :price_per_litre, :total_amount, :odometer_reading, :payment_method, :uid, :uid)
                ON CONFLICT (id) DO UPDATE SET
                  fuel_station = EXCLUDED.fuel_station,
                  litres = EXCLUDED.litres,
                  price_per_litre = EXCLUDED.price_per_litre,
                  total_amount = EXCLUDED.total_amount,
                  odometer_reading = EXCLUDED.odometer_reading,
                  payment_method = EXCLUDED.payment_method,
                  updated_by = :uid
                WHERE public.fuel_records.business_id = :bid
                """
            ),
            {
                "id": rec_id,
                "bid": biz_id,
                "uid": uid,
                "purchase_date": d.get("purchase_date"),
                "fuel_station": d.get("fuel_station"),
                "litres": d.get("litres"),
                "price_per_litre": d.get("price_per_litre"),
                "total_amount": d.get("total_amount", 0),
                "odometer_reading": d.get("odometer_reading"),
                "payment_method": d.get("payment_method", "Cash"),
            },
        )
    elif et == "expense":
        db.execute(
            text(
                """
                INSERT INTO public.expenses (id, business_id, expense_date, category, description, vendor, amount, payment_method, created_by, updated_by)
                VALUES (:id, :bid, :expense_date, :category, :description, :vendor, :amount, :payment_method, :uid, :uid)
                ON CONFLICT (id) DO UPDATE SET
                  category = EXCLUDED.category,
                  description = EXCLUDED.description,
                  vendor = EXCLUDED.vendor,
                  amount = EXCLUDED.amount,
                  payment_method = EXCLUDED.payment_method,
                  updated_by = :uid
                WHERE public.expenses.business_id = :bid
                """
            ),
            {
                "id": rec_id,
                "bid": biz_id,
                "uid": uid,
                "expense_date": d.get("expense_date"),
                "category": d.get("category"),
                "description": d.get("description"),
                "vendor": d.get("vendor"),
                "amount": d.get("amount"),
                "payment_method": d.get("payment_method", "Cash"),
            },
        )

    db.commit()
    return {"status": "synced", "entity_type": et, "id": rec_id, "meta": json.dumps({"biz": biz_id})}


class FeedbackCreateRequest(BaseModel):
    feedback_type: Literal["review", "feedback", "suggestion", "bug"] = "review"
    rating: int | None = Field(default=None, ge=1, le=5)
    subject: str | None = Field(default=None, max_length=120)
    message: str = Field(min_length=3, max_length=1000)


_DEFAULT_FEEDBACK_SUBJECTS = {
    "review": "Driver Review",
    "feedback": "Driver Feedback",
    "suggestion": "Driver Suggestion",
    "bug": "Bug Report",
}


@router.post("/feedback", status_code=status.HTTP_201_CREATED)
def submit_driver_feedback(
    payload: FeedbackCreateRequest,
    user: AuthenticatedUser = Depends(require_role("driver")),
    db: Session = Depends(get_db),
):
    if payload.feedback_type == "review" and payload.rating is None:
        raise HTTPException(status_code=400, detail="Please select a 1 to 5 star rating for a review.")

    subject = (payload.subject or "").strip()
    if len(subject) < 2:
        subject = _DEFAULT_FEEDBACK_SUBJECTS.get(payload.feedback_type, "Driver Feedback")

    row = db.execute(
        text(
            """
            INSERT INTO public.driver_feedback (driver_id, feedback_type, rating, subject, message, status)
            VALUES (:uid, :ftype, :rating, :subject, :message, 'open')
            RETURNING id, feedback_type, rating, subject, message, status, admin_reply, created_at
            """
        ),
        {
            "uid": str(user.id),
            "ftype": payload.feedback_type,
            "rating": payload.rating,
            "subject": subject,
            "message": payload.message.strip(),
        },
    ).mappings().first()
    db.commit()
    return dict(row)


@router.get("/feedback")
def list_my_feedback(
    user: AuthenticatedUser = Depends(require_role("driver")),
    db: Session = Depends(get_db),
):
    rows = db.execute(
        text(
            """
            SELECT id, feedback_type, rating, subject, message, status, admin_reply, created_at, updated_at
              FROM public.driver_feedback
             WHERE driver_id = :uid
             ORDER BY created_at DESC
            """
        ),
        {"uid": str(user.id)},
    ).mappings().all()
    return [dict(r) for r in rows]
