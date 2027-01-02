from __future__ import annotations

import json
import logging
import uuid
from datetime import date, datetime
from typing import Any, Literal

from fastapi import APIRouter, Depends, HTTPException, status
from fastapi.exceptions import RequestValidationError
from pydantic import BaseModel, Field, ValidationError
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.database import get_db
from app.core.dependencies import AuthenticatedUser, require_role

router = APIRouter(prefix="/driver", tags=["Driver"])
logger = logging.getLogger("tempotrack.driver.sync")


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


class CompanySyncData(BaseModel):
    id: uuid.UUID
    name: str | None = None
    contact_person: str | None = None
    phone: str | None = None
    location: str | None = None
    version: int | None = Field(default=None, ge=1)
    deleted_at: datetime | None = None


class CustomerSyncData(BaseModel):
    id: uuid.UUID
    customer_type: Literal["individual", "business"] = "individual"
    customer_name: str | None = None
    phone: str | None = None
    address: str | None = None
    notes: str | None = None
    version: int | None = Field(default=None, ge=1)
    deleted_at: datetime | None = None


class TripItemSyncData(BaseModel):
    id: uuid.UUID
    item_name: str
    quantity: float = Field(gt=0)
    unit: str = "kg"
    deleted_at: datetime | None = None


class TripSyncData(BaseModel):
    id: uuid.UUID
    trip_code: str | None = None
    trip_date: date | None = None
    start_time: str | None = None
    planned_at: datetime | None = None
    trip_category: str = "Industrial Goods Transport"
    pickup_company_id: uuid.UUID | None = None
    pickup_location_type: str = "company"
    pickup_customer_id: uuid.UUID | None = None
    pickup_location_name: str | None = None
    pickup_location: str | None = None
    pickup_address: str | None = None
    pickup_contact_name: str | None = None
    pickup_phone: str | None = None
    destination_company_id: uuid.UUID | None = None
    destination_location_type: str = "company"
    destination_customer_id: uuid.UUID | None = None
    destination_location_name: str | None = None
    destination_location: str | None = None
    destination_address: str | None = None
    destination_contact_name: str | None = None
    destination_phone: str | None = None
    distance_km: float = Field(default=0, ge=0)
    base_charge: float = Field(default=0, ge=0)
    additional_charge: float = Field(default=0, ge=0)
    total_revenue: float = Field(default=0, ge=0)
    status: str = "Completed"
    notes: str | None = None
    version: int | None = Field(default=None, ge=1)
    deleted_at: datetime | None = None
    items: list[TripItemSyncData] | None = None


class PaymentSyncData(BaseModel):
    id: uuid.UUID
    trip_id: uuid.UUID | None = None
    company_id: uuid.UUID | None = None
    payment_date: date | None = None
    amount: float | None = Field(default=None, gt=0)
    payment_method: str = "Cash"
    reference_no: str | None = None
    version: int | None = Field(default=None, ge=1)
    deleted_at: datetime | None = None


class FuelRecordSyncData(BaseModel):
    id: uuid.UUID
    purchase_date: date | None = None
    fuel_station: str | None = None
    litres: float | None = Field(default=None, gt=0)
    price_per_litre: float | None = Field(default=None, gt=0)
    total_amount: float = Field(default=0, ge=0)
    odometer_reading: float | None = Field(default=None, ge=0)
    payment_method: str = "Cash"
    version: int | None = Field(default=None, ge=1)
    deleted_at: datetime | None = None


class ExpenseSyncData(BaseModel):
    id: uuid.UUID
    expense_date: date | None = None
    category: str | None = None
    description: str | None = None
    vendor: str | None = None
    amount: float | None = Field(default=None, gt=0)
    payment_method: str = "Cash"
    version: int | None = Field(default=None, ge=1)
    deleted_at: datetime | None = None


_ENTITY_SCHEMAS: dict[str, type[BaseModel]] = {
    "company": CompanySyncData,
    "customer": CustomerSyncData,
    "trip": TripSyncData,
    "payment": PaymentSyncData,
    "fuel_record": FuelRecordSyncData,
    "expense": ExpenseSyncData,
}


def _validate_entity_data(entity_type: str, raw_data: dict[str, Any]) -> BaseModel:
    schema_cls = _ENTITY_SCHEMAS[entity_type]
    try:
        return schema_cls.model_validate(raw_data)
    except ValidationError as exc:
        errors = []
        for err in exc.errors():
            e = dict(err)
            e["loc"] = ("body", "data", *err.get("loc", ()))
            errors.append(e)
        raise RequestValidationError(errors) from exc


def _iso(val: Any) -> Any:
    if isinstance(val, (datetime, date)):
        return val.isoformat()
    if isinstance(val, uuid.UUID):
        return str(val)
    return val


def _serialize_row(row: Any) -> dict[str, Any]:
    return {k: _iso(v) for k, v in dict(row).items()}


def _raise_conflict(
    *,
    entity_type: str,
    rec_id: str,
    client_version: int,
    server_row: Any,
) -> None:
    serialized = _serialize_row(server_row)
    raise HTTPException(
        status_code=status.HTTP_409_CONFLICT,
        detail={
            "code": "version_conflict",
            "message": f"Conflict on {entity_type} {rec_id}: server version is {serialized.get('version')}, client sent {client_version}.",
            "entity_type": entity_type,
            "id": rec_id,
            "client_version": client_version,
            "server_version": serialized.get("version"),
            "server_updated_at": serialized.get("updated_at"),
            "server_record": serialized,
        },
    )


def _check_existing_and_version(
    db: Session,
    *,
    table: str,
    select_cols: str,
    owner_col: str,
    owner_val: str,
    entity_type: str,
    rec_id: str,
    client_version: int | None,
) -> dict[str, Any] | None:
    row = (
        db.execute(
            text(f"SELECT {owner_col}, {select_cols} FROM public.{table} WHERE id = :id FOR UPDATE"),
            {"id": rec_id},
        )
        .mappings()
        .first()
    )
    if not row:
        return None
    if str(row[owner_col]) != owner_val:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"You do not have permission to modify this {entity_type}.",
        )
    server_version = row.get("version")
    if client_version is None:
        # Temporary V1.0 APK compatibility: log missing version so old-client
        # traffic can be monitored before enforcing mandatory OCC.
        logger.warning(
            "driver_sync_missing_client_version entity_type=%s id=%s owner_col=%s owner_id=%s server_version=%s",
            entity_type,
            rec_id,
            owner_col,
            owner_val,
            server_version,
        )
    elif server_version is not None and int(server_version) != int(client_version):
        _raise_conflict(
            entity_type=entity_type,
            rec_id=rec_id,
            client_version=client_version,
            server_row=row,
        )
    return dict(row)


def _build_sync_response(
    *,
    entity_type: str,
    rec_id: str,
    biz_id: str,
    returning_row: Any,
) -> dict[str, Any]:
    return {
        "status": "synced",
        "entity_type": entity_type,
        "id": rec_id,
        "version": int(returning_row["version"]) if returning_row and returning_row.get("version") is not None else 1,
        "updated_at": _iso(returning_row.get("updated_at")) if returning_row else None,
        "deleted_at": _iso(returning_row.get("deleted_at")) if returning_row else None,
        "meta": json.dumps({"biz": biz_id}),
    }


def _sync_trip_items(
    db: Session,
    *,
    trip_id: str,
    biz_id: str,
    items: list[TripItemSyncData],
) -> None:
    active_ids: list[str] = []
    for item in items:
        item_id = str(item.id)
        if item.deleted_at is None:
            active_ids.append(item_id)
        db.execute(
            text(
                """
                INSERT INTO public.trip_items (id, trip_id, business_id, item_name, quantity, unit, deleted_at)
                VALUES (:id, :trip_id, :bid, :item_name, :quantity, :unit, :deleted_at)
                ON CONFLICT (id) DO UPDATE SET
                  item_name = EXCLUDED.item_name,
                  quantity = EXCLUDED.quantity,
                  unit = EXCLUDED.unit,
                  deleted_at = EXCLUDED.deleted_at
                WHERE public.trip_items.business_id = :bid
                  AND public.trip_items.trip_id = :trip_id
                """
            ),
            {
                "id": item_id,
                "trip_id": trip_id,
                "bid": biz_id,
                "item_name": item.item_name,
                "quantity": item.quantity,
                "unit": item.unit,
                "deleted_at": item.deleted_at,
            },
        )

    # Soft-delete any previously active items for this trip that were removed locally.
    if active_ids:
        db.execute(
            text(
                """
                UPDATE public.trip_items
                   SET deleted_at = NOW()
                 WHERE trip_id = :trip_id
                   AND business_id = :bid
                   AND deleted_at IS NULL
                   AND NOT (id = ANY(CAST(:active_ids AS uuid[])))
                """
            ),
            {"trip_id": trip_id, "bid": biz_id, "active_ids": active_ids},
        )
    else:
        db.execute(
            text(
                """
                UPDATE public.trip_items
                   SET deleted_at = NOW()
                 WHERE trip_id = :trip_id
                   AND business_id = :bid
                   AND deleted_at IS NULL
                """
            ),
            {"trip_id": trip_id, "bid": biz_id},
        )


@router.get("/workspace")
def get_workspace(
    user: AuthenticatedUser = Depends(require_role("driver")),
    db: Session = Depends(get_db),
):
    biz_id = _ensure_driver_business_id(db, user)
    return {"business_id": str(biz_id), "driver_id": str(user.id)}


class VehicleNumberRequest(BaseModel):
    vehicle_number: str = Field(min_length=4, max_length=32)


@router.get("/vehicle")
def get_driver_vehicle(
    user: AuthenticatedUser = Depends(require_role("driver")),
    db: Session = Depends(get_db),
):
    biz_id = str(_ensure_driver_business_id(db, user))
    row = db.execute(
        text(
            """
            SELECT id, registration_no, vehicle_name, fuel_type, is_active
              FROM public.vehicles
             WHERE business_id = :bid AND deleted_at IS NULL AND is_active = TRUE
             ORDER BY updated_at DESC, created_at DESC
             LIMIT 1
            """
        ),
        {"bid": biz_id},
    ).mappings().first()
    if not row:
        return {"vehicle_number": None, "vehicle_name": None}
    return {
        "id": str(row["id"]),
        "vehicle_number": row["registration_no"],
        "vehicle_name": row["vehicle_name"],
        "fuel_type": row["fuel_type"],
    }


@router.put("/vehicle")
def update_driver_vehicle(
    payload: VehicleNumberRequest,
    user: AuthenticatedUser = Depends(require_role("driver")),
    db: Session = Depends(get_db),
):
    biz_id = str(_ensure_driver_business_id(db, user))
    reg_no = " ".join(payload.vehicle_number.strip().upper().split())
    if len(reg_no) < 4:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="Please enter a valid vehicle number (e.g. TN 37 AB 1234).",
        )

    existing = db.execute(
        text(
            """
            SELECT id
              FROM public.vehicles
             WHERE business_id = :bid AND deleted_at IS NULL
             ORDER BY updated_at DESC, created_at DESC
             LIMIT 1
            """
        ),
        {"bid": biz_id},
    ).fetchone()
    if existing:
        row = db.execute(
            text(
                """
                UPDATE public.vehicles
                   SET registration_no = :reg_no,
                       is_active = TRUE
                 WHERE id = :vid
             RETURNING id, registration_no, vehicle_name, fuel_type
                """
            ),
            {"vid": str(existing[0]), "reg_no": reg_no},
        ).mappings().first()
    else:
        row = db.execute(
            text(
                """
                INSERT INTO public.vehicles (business_id, registration_no, vehicle_name, fuel_type, is_active)
                VALUES (:bid, :reg_no, :vname, 'Diesel', TRUE)
            RETURNING id, registration_no, vehicle_name, fuel_type
                """
            ),
            {
                "bid": biz_id,
                "reg_no": reg_no,
                "vname": f"{user.full_name.strip() or 'Driver'} Tempo",
            },
        ).mappings().first()
    db.commit()
    return {
        "id": str(row["id"]),
        "vehicle_number": row["registration_no"],
        "vehicle_name": row["vehicle_name"],
        "fuel_type": row["fuel_type"],
    }


class DriverProfileUpdateRequest(BaseModel):
    full_name: str = Field(min_length=2, max_length=120)
    phone: str | None = Field(default=None, max_length=20)
    preferred_language: Literal["en", "ta"] | None = None
    vehicle_number: str | None = Field(default=None, max_length=32)


@router.put("/profile")
def update_driver_profile(
    payload: DriverProfileUpdateRequest,
    user: AuthenticatedUser = Depends(require_role("driver")),
    db: Session = Depends(get_db),
):
    """Updates editable profile fields and optional constant vehicle number."""
    full_name = payload.full_name.strip()
    phone = (payload.phone or "").strip() or None
    lang = payload.preferred_language or user.preferred_language

    db.execute(
        text(
            """
            UPDATE public.profiles
               SET full_name = :full_name,
                   phone = :phone,
                   preferred_language = :lang
             WHERE id = :uid
            """
        ),
        {"uid": str(user.id), "full_name": full_name, "phone": phone, "lang": lang},
    )

    saved_vehicle: str | None = None
    biz_id = str(_ensure_driver_business_id(db, user))
    if payload.vehicle_number is not None:
        reg_no = " ".join(payload.vehicle_number.strip().upper().split())
        if reg_no:
            if len(reg_no) < 4:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail="Please enter a valid vehicle number (e.g. TN 37 AB 1234).",
                )
            existing = db.execute(
                text(
                    """
                    SELECT id
                      FROM public.vehicles
                     WHERE business_id = :bid AND deleted_at IS NULL
                     ORDER BY updated_at DESC, created_at DESC
                     LIMIT 1
                    """
                ),
                {"bid": biz_id},
            ).fetchone()
            if existing:
                db.execute(
                    text(
                        """
                        UPDATE public.vehicles
                           SET registration_no = :reg_no,
                               is_active = TRUE
                         WHERE id = :vid
                        """
                    ),
                    {"vid": str(existing[0]), "reg_no": reg_no},
                )
            else:
                db.execute(
                    text(
                        """
                        INSERT INTO public.vehicles (business_id, registration_no, vehicle_name, fuel_type, is_active)
                        VALUES (:bid, :reg_no, :vname, 'Diesel', TRUE)
                        """
                    ),
                    {"bid": biz_id, "reg_no": reg_no, "vname": f"{full_name} Tempo"},
                )
            saved_vehicle = reg_no
    else:
        row = db.execute(
            text(
                """
                SELECT registration_no
                  FROM public.vehicles
                 WHERE business_id = :bid AND deleted_at IS NULL AND is_active = TRUE
                 ORDER BY updated_at DESC, created_at DESC
                 LIMIT 1
                """
            ),
            {"bid": biz_id},
        ).fetchone()
        saved_vehicle = str(row[0]) if row and row[0] else None

    db.commit()
    return {
        "id": str(user.id),
        "email": user.email,
        "full_name": full_name,
        "phone": phone,
        "preferred_language": lang,
        "role": user.role,
        "vehicle_number": saved_vehicle,
    }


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
            "SELECT id, name, contact_person, phone, location, version, updated_at, deleted_at FROM public.companies WHERE business_id = :bid AND deleted_at IS NULL",
            {"bid": biz_id},
        ),
        "customers": _rows(
            "SELECT id, customer_type, customer_name, phone, address, notes, version, updated_at, deleted_at FROM public.customers WHERE owner_user_id = :uid",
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
            "SELECT id, trip_id, item_name, quantity, unit, version, updated_at, deleted_at FROM public.trip_items WHERE business_id = :bid AND deleted_at IS NULL",
            {"bid": biz_id},
        ),
        "payments": _rows(
            "SELECT id, trip_id, company_id, payment_date, amount, payment_method, reference_no, version, updated_at, deleted_at FROM public.payments WHERE business_id = :bid AND deleted_at IS NULL",
            {"bid": biz_id},
        ),
        "fuel_records": _rows(
            "SELECT id, purchase_date, fuel_station, litres, price_per_litre, total_amount, odometer_reading, payment_method, version, updated_at, deleted_at FROM public.fuel_records WHERE business_id = :bid AND deleted_at IS NULL",
            {"bid": biz_id},
        ),
        "expenses": _rows(
            "SELECT id, expense_date, category, description, vendor, amount, payment_method, version, updated_at, deleted_at FROM public.expenses WHERE business_id = :bid AND deleted_at IS NULL",
            {"bid": biz_id},
        ),
    }


@router.post("/sync/upsert")
def upsert_driver_record(
    payload: UpsertPayload,
    user: AuthenticatedUser = Depends(require_role("driver")),
    db: Session = Depends(get_db),
):
    et = payload.entity_type
    validated = _validate_entity_data(et, payload.data)
    fields = validated.model_fields_set

    biz_id = str(_ensure_driver_business_id(db, user))
    uid = str(user.id)
    rec_id = str(validated.id)
    client_version = getattr(validated, "version", None)
    returning_row: Any = None

    if et == "company":
        assert isinstance(validated, CompanySyncData)
        existing = _check_existing_and_version(
            db,
            table="companies",
            select_cols="id, name, contact_person, phone, location, version, updated_at, deleted_at",
            owner_col="business_id",
            owner_val=biz_id,
            entity_type=et,
            rec_id=rec_id,
            client_version=client_version,
        )
        if existing is None:
            returning_row = db.execute(
                text(
                    """
                    INSERT INTO public.companies (
                      id, business_id, name, contact_person, phone, location, created_by, updated_by, deleted_at
                    ) VALUES (
                      :id, :bid, :name, :contact_person, :phone, :location, :uid, :uid, :deleted_at
                    )
                    RETURNING version, updated_at, deleted_at
                    """
                ),
                {
                    "id": rec_id,
                    "bid": biz_id,
                    "uid": uid,
                    "name": validated.name,
                    "contact_person": validated.contact_person,
                    "phone": validated.phone,
                    "location": validated.location,
                    "deleted_at": validated.deleted_at,
                },
            ).mappings().first()
        else:
            params = {
                "id": rec_id,
                "bid": biz_id,
                "uid": uid,
                "expected_version": int(existing["version"]),
                "name": validated.name if "name" in fields else existing["name"],
                "contact_person": validated.contact_person if "contact_person" in fields else existing["contact_person"],
                "phone": validated.phone if "phone" in fields else existing["phone"],
                "location": validated.location if "location" in fields else existing["location"],
                "deleted_at": validated.deleted_at if "deleted_at" in fields else existing["deleted_at"],
            }
            returning_row = db.execute(
                text(
                    """
                    UPDATE public.companies
                       SET name = :name,
                           contact_person = :contact_person,
                           phone = :phone,
                           location = :location,
                           deleted_at = :deleted_at,
                           updated_by = :uid
                     WHERE id = :id
                       AND business_id = :bid
                       AND version = :expected_version
                 RETURNING version, updated_at, deleted_at
                    """
                ),
                params,
            ).mappings().first()
            if returning_row is None:
                latest = db.execute(
                    text("SELECT id, name, contact_person, phone, location, version, updated_at, deleted_at FROM public.companies WHERE id = :id"),
                    {"id": rec_id},
                ).mappings().first()
                _raise_conflict(
                    entity_type=et,
                    rec_id=rec_id,
                    client_version=client_version or int(existing["version"]),
                    server_row=latest or existing,
                )

    elif et == "customer":
        assert isinstance(validated, CustomerSyncData)
        existing = _check_existing_and_version(
            db,
            table="customers",
            select_cols="id, customer_type, customer_name, phone, address, notes, version, updated_at, deleted_at",
            owner_col="owner_user_id",
            owner_val=uid,
            entity_type=et,
            rec_id=rec_id,
            client_version=client_version,
        )
        if existing is None:
            returning_row = db.execute(
                text(
                    """
                    INSERT INTO public.customers (
                      id, owner_user_id, customer_type, customer_name, phone, address, notes, deleted_at
                    ) VALUES (
                      :id, :uid, :ctype, :cname, :phone, :address, :notes, :deleted_at
                    )
                    RETURNING version, updated_at, deleted_at
                    """
                ),
                {
                    "id": rec_id,
                    "uid": uid,
                    "ctype": validated.customer_type,
                    "cname": validated.customer_name,
                    "phone": validated.phone,
                    "address": validated.address,
                    "notes": validated.notes,
                    "deleted_at": validated.deleted_at,
                },
            ).mappings().first()
        else:
            params = {
                "id": rec_id,
                "uid": uid,
                "expected_version": int(existing["version"]),
                "ctype": validated.customer_type if "customer_type" in fields else existing["customer_type"],
                "cname": validated.customer_name if "customer_name" in fields else existing["customer_name"],
                "phone": validated.phone if "phone" in fields else existing["phone"],
                "address": validated.address if "address" in fields else existing["address"],
                "notes": validated.notes if "notes" in fields else existing["notes"],
                "deleted_at": validated.deleted_at if "deleted_at" in fields else existing["deleted_at"],
            }
            returning_row = db.execute(
                text(
                    """
                    UPDATE public.customers
                       SET customer_type = :ctype,
                           customer_name = :cname,
                           phone = :phone,
                           address = :address,
                           notes = :notes,
                           deleted_at = :deleted_at
                     WHERE id = :id
                       AND owner_user_id = :uid
                       AND version = :expected_version
                 RETURNING version, updated_at, deleted_at
                    """
                ),
                params,
            ).mappings().first()
            if returning_row is None:
                latest = db.execute(
                    text("SELECT id, customer_type, customer_name, phone, address, notes, version, updated_at, deleted_at FROM public.customers WHERE id = :id"),
                    {"id": rec_id},
                ).mappings().first()
                _raise_conflict(
                    entity_type=et,
                    rec_id=rec_id,
                    client_version=client_version or int(existing["version"]),
                    server_row=latest or existing,
                )

    elif et == "trip":
        assert isinstance(validated, TripSyncData)
        existing = _check_existing_and_version(
            db,
            table="trips",
            select_cols=(
                "id, trip_code, trip_date, start_time, planned_at, trip_category, "
                "pickup_company_id, pickup_location_type, pickup_customer_id, "
                "pickup_location_name, pickup_location, pickup_address, "
                "pickup_contact_name, pickup_phone, "
                "destination_company_id, destination_location_type, destination_customer_id, "
                "destination_location_name, destination_location, destination_address, "
                "destination_contact_name, destination_phone, "
                "distance_km, base_charge, additional_charge, total_revenue, "
                "status, notes, version, updated_at, deleted_at"
            ),
            owner_col="business_id",
            owner_val=biz_id,
            entity_type=et,
            rec_id=rec_id,
            client_version=client_version,
        )
        if existing is None:
            returning_row = db.execute(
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
                      :pickup_company_id, :pickup_location_type, :pickup_customer_id,
                      :pickup_location_name, :pickup_location, :pickup_address,
                      :pickup_contact_name, :pickup_phone,
                      :destination_company_id, :destination_location_type, :destination_customer_id,
                      :destination_location_name, :destination_location, :destination_address,
                      :destination_contact_name, :destination_phone,
                      :distance_km, :base_charge, :additional_charge, :total_revenue,
                      :status, :notes, :uid, :uid, :deleted_at
                    )
                    RETURNING version, updated_at, deleted_at
                    """
                ),
                {
                    "id": rec_id,
                    "bid": biz_id,
                    "uid": uid,
                    "trip_code": validated.trip_code,
                    "trip_date": validated.trip_date,
                    "start_time": validated.start_time,
                    "planned_at": validated.planned_at,
                    "trip_category": validated.trip_category,
                    "pickup_company_id": str(validated.pickup_company_id) if validated.pickup_company_id else None,
                    "pickup_location_type": validated.pickup_location_type,
                    "pickup_customer_id": str(validated.pickup_customer_id) if validated.pickup_customer_id else None,
                    "pickup_location_name": validated.pickup_location_name,
                    "pickup_location": validated.pickup_location or validated.pickup_address,
                    "pickup_address": validated.pickup_address,
                    "pickup_contact_name": validated.pickup_contact_name,
                    "pickup_phone": validated.pickup_phone,
                    "destination_company_id": str(validated.destination_company_id) if validated.destination_company_id else None,
                    "destination_location_type": validated.destination_location_type,
                    "destination_customer_id": str(validated.destination_customer_id) if validated.destination_customer_id else None,
                    "destination_location_name": validated.destination_location_name,
                    "destination_location": validated.destination_location or validated.destination_address,
                    "destination_address": validated.destination_address,
                    "destination_contact_name": validated.destination_contact_name,
                    "destination_phone": validated.destination_phone,
                    "distance_km": validated.distance_km,
                    "base_charge": validated.base_charge,
                    "additional_charge": validated.additional_charge,
                    "total_revenue": validated.total_revenue,
                    "status": validated.status,
                    "notes": validated.notes,
                    "deleted_at": validated.deleted_at,
                },
            ).mappings().first()
        else:
            pickup_loc_val = (
                (validated.pickup_location or validated.pickup_address)
                if ("pickup_location" in fields or "pickup_address" in fields)
                else existing["pickup_location"]
            )
            dest_loc_val = (
                (validated.destination_location or validated.destination_address)
                if ("destination_location" in fields or "destination_address" in fields)
                else existing["destination_location"]
            )
            params = {
                "id": rec_id,
                "bid": biz_id,
                "uid": uid,
                "expected_version": int(existing["version"]),
                "trip_code": validated.trip_code if "trip_code" in fields else existing["trip_code"],
                "trip_date": validated.trip_date if "trip_date" in fields else existing["trip_date"],
                "start_time": validated.start_time if "start_time" in fields else existing["start_time"],
                "planned_at": validated.planned_at if "planned_at" in fields else existing["planned_at"],
                "trip_category": validated.trip_category if "trip_category" in fields else existing["trip_category"],
                "pickup_company_id": (
                    (str(validated.pickup_company_id) if validated.pickup_company_id else None)
                    if "pickup_company_id" in fields
                    else existing["pickup_company_id"]
                ),
                "pickup_location_type": validated.pickup_location_type if "pickup_location_type" in fields else existing["pickup_location_type"],
                "pickup_customer_id": (
                    (str(validated.pickup_customer_id) if validated.pickup_customer_id else None)
                    if "pickup_customer_id" in fields
                    else existing["pickup_customer_id"]
                ),
                "pickup_location_name": validated.pickup_location_name if "pickup_location_name" in fields else existing["pickup_location_name"],
                "pickup_location": pickup_loc_val,
                "pickup_address": validated.pickup_address if "pickup_address" in fields else existing["pickup_address"],
                "pickup_contact_name": validated.pickup_contact_name if "pickup_contact_name" in fields else existing["pickup_contact_name"],
                "pickup_phone": validated.pickup_phone if "pickup_phone" in fields else existing["pickup_phone"],
                "destination_company_id": (
                    (str(validated.destination_company_id) if validated.destination_company_id else None)
                    if "destination_company_id" in fields
                    else existing["destination_company_id"]
                ),
                "destination_location_type": validated.destination_location_type if "destination_location_type" in fields else existing["destination_location_type"],
                "destination_customer_id": (
                    (str(validated.destination_customer_id) if validated.destination_customer_id else None)
                    if "destination_customer_id" in fields
                    else existing["destination_customer_id"]
                ),
                "destination_location_name": validated.destination_location_name if "destination_location_name" in fields else existing["destination_location_name"],
                "destination_location": dest_loc_val,
                "destination_address": validated.destination_address if "destination_address" in fields else existing["destination_address"],
                "destination_contact_name": validated.destination_contact_name if "destination_contact_name" in fields else existing["destination_contact_name"],
                "destination_phone": validated.destination_phone if "destination_phone" in fields else existing["destination_phone"],
                "distance_km": validated.distance_km if "distance_km" in fields else existing["distance_km"],
                "base_charge": validated.base_charge if "base_charge" in fields else existing["base_charge"],
                "additional_charge": validated.additional_charge if "additional_charge" in fields else existing["additional_charge"],
                "total_revenue": validated.total_revenue if "total_revenue" in fields else existing["total_revenue"],
                "status": validated.status if "status" in fields else existing["status"],
                "notes": validated.notes if "notes" in fields else existing["notes"],
                "deleted_at": validated.deleted_at if "deleted_at" in fields else existing["deleted_at"],
            }
            returning_row = db.execute(
                text(
                    """
                    UPDATE public.trips
                       SET trip_code = :trip_code,
                           trip_date = :trip_date,
                           start_time = :start_time,
                           planned_at = :planned_at,
                           trip_category = :trip_category,
                           pickup_company_id = :pickup_company_id,
                           pickup_location_type = :pickup_location_type,
                           pickup_customer_id = :pickup_customer_id,
                           pickup_location_name = :pickup_location_name,
                           pickup_location = :pickup_location,
                           pickup_address = :pickup_address,
                           pickup_contact_name = :pickup_contact_name,
                           pickup_phone = :pickup_phone,
                           destination_company_id = :destination_company_id,
                           destination_location_type = :destination_location_type,
                           destination_customer_id = :destination_customer_id,
                           destination_location_name = :destination_location_name,
                           destination_location = :destination_location,
                           destination_address = :destination_address,
                           destination_contact_name = :destination_contact_name,
                           destination_phone = :destination_phone,
                           distance_km = :distance_km,
                           base_charge = :base_charge,
                           additional_charge = :additional_charge,
                           total_revenue = :total_revenue,
                           status = :status,
                           notes = :notes,
                           updated_by = :uid,
                           deleted_at = :deleted_at
                     WHERE id = :id
                       AND business_id = :bid
                       AND version = :expected_version
                 RETURNING version, updated_at, deleted_at
                    """
                ),
                params,
            ).mappings().first()
            if returning_row is None:
                latest = db.execute(
                    text("SELECT id, trip_code, trip_date, status, total_revenue, version, updated_at, deleted_at FROM public.trips WHERE id = :id"),
                    {"id": rec_id},
                ).mappings().first()
                _raise_conflict(
                    entity_type=et,
                    rec_id=rec_id,
                    client_version=client_version or int(existing["version"]),
                    server_row=latest or existing,
                )

        if validated.items is not None:
            _sync_trip_items(db, trip_id=rec_id, biz_id=biz_id, items=validated.items)

    elif et == "payment":
        assert isinstance(validated, PaymentSyncData)
        existing = _check_existing_and_version(
            db,
            table="payments",
            select_cols="id, trip_id, company_id, payment_date, amount, payment_method, reference_no, version, updated_at, deleted_at",
            owner_col="business_id",
            owner_val=biz_id,
            entity_type=et,
            rec_id=rec_id,
            client_version=client_version,
        )
        if existing is None:
            returning_row = db.execute(
                text(
                    """
                    INSERT INTO public.payments (
                      id, business_id, trip_id, company_id, payment_date, amount, payment_method, reference_no, created_by, updated_by, deleted_at
                    ) VALUES (
                      :id, :bid, :trip_id, :company_id, :payment_date, :amount, :payment_method, :reference_no, :uid, :uid, :deleted_at
                    )
                    RETURNING version, updated_at, deleted_at
                    """
                ),
                {
                    "id": rec_id,
                    "bid": biz_id,
                    "uid": uid,
                    "trip_id": str(validated.trip_id) if validated.trip_id else None,
                    "company_id": str(validated.company_id) if validated.company_id else None,
                    "payment_date": validated.payment_date,
                    "amount": validated.amount,
                    "payment_method": validated.payment_method,
                    "reference_no": validated.reference_no,
                    "deleted_at": validated.deleted_at,
                },
            ).mappings().first()
        else:
            params = {
                "id": rec_id,
                "bid": biz_id,
                "uid": uid,
                "expected_version": int(existing["version"]),
                "trip_id": (
                    (str(validated.trip_id) if validated.trip_id else None)
                    if "trip_id" in fields
                    else existing["trip_id"]
                ),
                "company_id": (
                    (str(validated.company_id) if validated.company_id else None)
                    if "company_id" in fields
                    else existing["company_id"]
                ),
                "payment_date": validated.payment_date if "payment_date" in fields else existing["payment_date"],
                "amount": validated.amount if "amount" in fields else existing["amount"],
                "payment_method": validated.payment_method if "payment_method" in fields else existing["payment_method"],
                "reference_no": validated.reference_no if "reference_no" in fields else existing["reference_no"],
                "deleted_at": validated.deleted_at if "deleted_at" in fields else existing["deleted_at"],
            }
            returning_row = db.execute(
                text(
                    """
                    UPDATE public.payments
                       SET trip_id = :trip_id,
                           company_id = :company_id,
                           payment_date = :payment_date,
                           amount = :amount,
                           payment_method = :payment_method,
                           reference_no = :reference_no,
                           deleted_at = :deleted_at,
                           updated_by = :uid
                     WHERE id = :id
                       AND business_id = :bid
                       AND version = :expected_version
                 RETURNING version, updated_at, deleted_at
                    """
                ),
                params,
            ).mappings().first()
            if returning_row is None:
                latest = db.execute(
                    text("SELECT id, trip_id, company_id, payment_date, amount, payment_method, reference_no, version, updated_at, deleted_at FROM public.payments WHERE id = :id"),
                    {"id": rec_id},
                ).mappings().first()
                _raise_conflict(
                    entity_type=et,
                    rec_id=rec_id,
                    client_version=client_version or int(existing["version"]),
                    server_row=latest or existing,
                )

    elif et == "fuel_record":
        assert isinstance(validated, FuelRecordSyncData)
        existing = _check_existing_and_version(
            db,
            table="fuel_records",
            select_cols="id, purchase_date, fuel_station, litres, price_per_litre, total_amount, odometer_reading, payment_method, version, updated_at, deleted_at",
            owner_col="business_id",
            owner_val=biz_id,
            entity_type=et,
            rec_id=rec_id,
            client_version=client_version,
        )
        if existing is None:
            returning_row = db.execute(
                text(
                    """
                    INSERT INTO public.fuel_records (
                      id, business_id, purchase_date, fuel_station, litres, price_per_litre, total_amount, odometer_reading, payment_method, created_by, updated_by, deleted_at
                    ) VALUES (
                      :id, :bid, :purchase_date, :fuel_station, :litres, :price_per_litre, :total_amount, :odometer_reading, :payment_method, :uid, :uid, :deleted_at
                    )
                    RETURNING version, updated_at, deleted_at
                    """
                ),
                {
                    "id": rec_id,
                    "bid": biz_id,
                    "uid": uid,
                    "purchase_date": validated.purchase_date,
                    "fuel_station": validated.fuel_station,
                    "litres": validated.litres,
                    "price_per_litre": validated.price_per_litre,
                    "total_amount": validated.total_amount,
                    "odometer_reading": validated.odometer_reading,
                    "payment_method": validated.payment_method,
                    "deleted_at": validated.deleted_at,
                },
            ).mappings().first()
        else:
            params = {
                "id": rec_id,
                "bid": biz_id,
                "uid": uid,
                "expected_version": int(existing["version"]),
                "purchase_date": validated.purchase_date if "purchase_date" in fields else existing["purchase_date"],
                "fuel_station": validated.fuel_station if "fuel_station" in fields else existing["fuel_station"],
                "litres": validated.litres if "litres" in fields else existing["litres"],
                "price_per_litre": validated.price_per_litre if "price_per_litre" in fields else existing["price_per_litre"],
                "total_amount": validated.total_amount if "total_amount" in fields else existing["total_amount"],
                "odometer_reading": validated.odometer_reading if "odometer_reading" in fields else existing["odometer_reading"],
                "payment_method": validated.payment_method if "payment_method" in fields else existing["payment_method"],
                "deleted_at": validated.deleted_at if "deleted_at" in fields else existing["deleted_at"],
            }
            returning_row = db.execute(
                text(
                    """
                    UPDATE public.fuel_records
                       SET purchase_date = :purchase_date,
                           fuel_station = :fuel_station,
                           litres = :litres,
                           price_per_litre = :price_per_litre,
                           total_amount = :total_amount,
                           odometer_reading = :odometer_reading,
                           payment_method = :payment_method,
                           deleted_at = :deleted_at,
                           updated_by = :uid
                     WHERE id = :id
                       AND business_id = :bid
                       AND version = :expected_version
                 RETURNING version, updated_at, deleted_at
                    """
                ),
                params,
            ).mappings().first()
            if returning_row is None:
                latest = db.execute(
                    text("SELECT id, purchase_date, fuel_station, litres, price_per_litre, total_amount, odometer_reading, payment_method, version, updated_at, deleted_at FROM public.fuel_records WHERE id = :id"),
                    {"id": rec_id},
                ).mappings().first()
                _raise_conflict(
                    entity_type=et,
                    rec_id=rec_id,
                    client_version=client_version or int(existing["version"]),
                    server_row=latest or existing,
                )

    elif et == "expense":
        assert isinstance(validated, ExpenseSyncData)
        existing = _check_existing_and_version(
            db,
            table="expenses",
            select_cols="id, expense_date, category, description, vendor, amount, payment_method, version, updated_at, deleted_at",
            owner_col="business_id",
            owner_val=biz_id,
            entity_type=et,
            rec_id=rec_id,
            client_version=client_version,
        )
        if existing is None:
            returning_row = db.execute(
                text(
                    """
                    INSERT INTO public.expenses (
                      id, business_id, expense_date, category, description, vendor, amount, payment_method, created_by, updated_by, deleted_at
                    ) VALUES (
                      :id, :bid, :expense_date, :category, :description, :vendor, :amount, :payment_method, :uid, :uid, :deleted_at
                    )
                    RETURNING version, updated_at, deleted_at
                    """
                ),
                {
                    "id": rec_id,
                    "bid": biz_id,
                    "uid": uid,
                    "expense_date": validated.expense_date,
                    "category": validated.category,
                    "description": validated.description,
                    "vendor": validated.vendor,
                    "amount": validated.amount,
                    "payment_method": validated.payment_method,
                    "deleted_at": validated.deleted_at,
                },
            ).mappings().first()
        else:
            params = {
                "id": rec_id,
                "bid": biz_id,
                "uid": uid,
                "expected_version": int(existing["version"]),
                "expense_date": validated.expense_date if "expense_date" in fields else existing["expense_date"],
                "category": validated.category if "category" in fields else existing["category"],
                "description": validated.description if "description" in fields else existing["description"],
                "vendor": validated.vendor if "vendor" in fields else existing["vendor"],
                "amount": validated.amount if "amount" in fields else existing["amount"],
                "payment_method": validated.payment_method if "payment_method" in fields else existing["payment_method"],
                "deleted_at": validated.deleted_at if "deleted_at" in fields else existing["deleted_at"],
            }
            returning_row = db.execute(
                text(
                    """
                    UPDATE public.expenses
                       SET expense_date = :expense_date,
                           category = :category,
                           description = :description,
                           vendor = :vendor,
                           amount = :amount,
                           payment_method = :payment_method,
                           deleted_at = :deleted_at,
                           updated_by = :uid
                     WHERE id = :id
                       AND business_id = :bid
                       AND version = :expected_version
                 RETURNING version, updated_at, deleted_at
                    """
                ),
                params,
            ).mappings().first()
            if returning_row is None:
                latest = db.execute(
                    text("SELECT id, expense_date, category, description, vendor, amount, payment_method, version, updated_at, deleted_at FROM public.expenses WHERE id = :id"),
                    {"id": rec_id},
                ).mappings().first()
                _raise_conflict(
                    entity_type=et,
                    rec_id=rec_id,
                    client_version=client_version or int(existing["version"]),
                    server_row=latest or existing,
                )

    db.commit()
    return _build_sync_response(
        entity_type=et,
        rec_id=rec_id,
        biz_id=biz_id,
        returning_row=returning_row,
    )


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
