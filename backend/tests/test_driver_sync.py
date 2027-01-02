from __future__ import annotations

import uuid
from datetime import datetime, timezone
from typing import Any

from fastapi.testclient import TestClient

from app.core.database import get_db
from app.core.dependencies import AuthenticatedUser, get_current_user
from app.main import app


DRIVER_ID = uuid.UUID("11111111-1111-1111-1111-111111111111")
BIZ_ID = uuid.UUID("22222222-2222-2222-2222-222222222222")
OTHER_BIZ_ID = uuid.UUID("33333333-3333-3333-3333-333333333333")
PICKUP_CO = uuid.UUID("44444444-4444-4444-4444-444444444444")
DEST_CO = uuid.UUID("55555555-5555-5555-5555-555555555555")
NOW = datetime(2027, 1, 1, 12, 0, 0, tzinfo=timezone.utc)


class _FakeResult:
    def __init__(self, rows: list[dict[str, Any]] | None = None, scalar_tuple: tuple | None = None):
        self._rows = rows or []
        self._tuple = scalar_tuple

    def fetchone(self):
        return self._tuple

    def mappings(self):
        return self

    def first(self):
        return self._rows[0] if self._rows else None

    def all(self):
        return self._rows


class _FakeSyncDB:
    """In-memory fake DB matching SQLAlchemy Session.execute() for driver sync unit tests."""

    def __init__(self):
        self.companies: dict[str, dict[str, Any]] = {}
        self.customers: dict[str, dict[str, Any]] = {}
        self.trips: dict[str, dict[str, Any]] = {}
        self.trip_items: dict[str, dict[str, Any]] = {}
        self.payments: dict[str, dict[str, Any]] = {}
        self.fuel_records: dict[str, dict[str, Any]] = {}
        self.expenses: dict[str, dict[str, Any]] = {}
        self.committed = 0

    def _store_for(self, table: str) -> dict[str, dict[str, Any]]:
        return getattr(self, table)

    def execute(self, statement, params: dict[str, Any] | None = None):
        sql = " ".join(str(statement).split())
        p = dict(params or {})

        if sql.startswith("SELECT business_id FROM public.business_members"):
            return _FakeResult(scalar_tuple=(BIZ_ID,))

        # SELECT ... FOR UPDATE (existence & version check)
        for table in ("companies", "customers", "trips", "payments", "fuel_records", "expenses"):
            if f"FROM public.{table} WHERE id = :id" in sql and sql.startswith("SELECT "):
                row = self._store_for(table).get(str(p["id"]))
                return _FakeResult([dict(row)] if row else [])

        # INSERT statements
        for table, owner_col in (
            ("companies", "business_id"),
            ("customers", "owner_user_id"),
            ("trips", "business_id"),
            ("payments", "business_id"),
            ("fuel_records", "business_id"),
            ("expenses", "business_id"),
        ):
            if sql.startswith(f"INSERT INTO public.{table} ("):
                rec_id = str(p["id"])
                row = {
                    **p,
                    "id": rec_id,
                    owner_col: p.get("bid") if owner_col == "business_id" else p.get("uid"),
                    "version": 1,
                    "updated_at": NOW,
                    "deleted_at": p.get("deleted_at"),
                }
                if table == "customers":
                    row["customer_type"] = p.get("ctype")
                    row["customer_name"] = p.get("cname")
                self._store_for(table)[rec_id] = row
                return _FakeResult([{"version": 1, "updated_at": NOW, "deleted_at": row["deleted_at"]}])

        # Trip items upsert
        if sql.startswith("INSERT INTO public.trip_items ("):
            item_id = str(p["id"])
            existing = self.trip_items.get(item_id)
            if existing:
                if existing["business_id"] == p["bid"] and existing["trip_id"] == p["trip_id"]:
                    existing.update(
                        item_name=p["item_name"],
                        quantity=p["quantity"],
                        unit=p["unit"],
                        deleted_at=p.get("deleted_at"),
                        version=existing["version"] + 1,
                        updated_at=NOW,
                    )
            else:
                self.trip_items[item_id] = {
                    "id": item_id,
                    "trip_id": p["trip_id"],
                    "business_id": p["bid"],
                    "item_name": p["item_name"],
                    "quantity": p["quantity"],
                    "unit": p["unit"],
                    "deleted_at": p.get("deleted_at"),
                    "version": 1,
                    "updated_at": NOW,
                }
            return _FakeResult()

        # Trip items soft-delete sweep
        if sql.startswith("UPDATE public.trip_items SET deleted_at = NOW()"):
            keep = set(p.get("active_ids") or [])
            for item in self.trip_items.values():
                if (
                    item["trip_id"] == p["trip_id"]
                    and item["business_id"] == p["bid"]
                    and item["deleted_at"] is None
                    and item["id"] not in keep
                ):
                    item["deleted_at"] = NOW
                    item["version"] += 1
            return _FakeResult()

        # OCC-checked UPDATE statements
        for table, owner_col in (
            ("companies", "business_id"),
            ("customers", "owner_user_id"),
            ("trips", "business_id"),
            ("payments", "business_id"),
            ("fuel_records", "business_id"),
            ("expenses", "business_id"),
        ):
            if sql.startswith(f"UPDATE public.{table} SET"):
                rec_id = str(p["id"])
                row = self._store_for(table).get(rec_id)
                owner_val = p.get("bid") if owner_col == "business_id" else p.get("uid")
                if not row or row[owner_col] != owner_val or row["version"] != p["expected_version"]:
                    return _FakeResult([])
                if table == "customers":
                    row["customer_type"] = p["ctype"]
                    row["customer_name"] = p["cname"]
                    row["phone"] = p["phone"]
                    row["address"] = p["address"]
                    row["notes"] = p["notes"]
                    row["deleted_at"] = p["deleted_at"]
                else:
                    for k, v in p.items():
                        if k not in ("id", "bid", "uid", "expected_version"):
                            row[k] = v
                row["version"] += 1
                row["updated_at"] = NOW
                return _FakeResult([{"version": row["version"], "updated_at": NOW, "deleted_at": row["deleted_at"]}])

        raise AssertionError(f"Unhandled SQL in fake DB: {sql}")

    def commit(self):
        self.committed += 1


def _make_client(fake_db: _FakeSyncDB) -> TestClient:
    def _override_user():
        return AuthenticatedUser(
            id=DRIVER_ID,
            email="driver@tempotrack.test",
            full_name="Test Driver",
            phone="9999999999",
            role="driver",
            preferred_language="en",
            is_active=True,
            is_email_verified=True,
        )

    def _override_db():
        yield fake_db

    app.dependency_overrides[get_current_user] = _override_user
    app.dependency_overrides[get_db] = _override_db
    return TestClient(app)


def _clear_overrides():
    app.dependency_overrides.clear()


def test_trip_insert_and_update_preserves_company_and_location_fields():
    db = _FakeSyncDB()
    client = _make_client(db)
    try:
        trip_id = str(uuid.uuid4())
        item1 = str(uuid.uuid4())

        # 1. Insert with company IDs + full pickup/destination details
        r1 = client.post(
            "/api/v1/driver/sync/upsert",
            json={
                "entity_type": "trip",
                "data": {
                    "id": trip_id,
                    "trip_code": "TRP-2027-001",
                    "trip_date": "2027-01-01",
                    "pickup_company_id": str(PICKUP_CO),
                    "pickup_location_name": "Alpha Factory",
                    "pickup_location": "Old Pickup Rd",
                    "pickup_address": "Old Pickup Rd",
                    "pickup_contact_name": "Ravi",
                    "pickup_phone": "9000000001",
                    "destination_company_id": str(DEST_CO),
                    "destination_location_name": "Beta Hub",
                    "destination_location": "Old Drop Rd",
                    "destination_address": "Old Drop Rd",
                    "destination_contact_name": "Kumar",
                    "destination_phone": "9000000002",
                    "distance_km": 25,
                    "base_charge": 2000,
                    "additional_charge": 500,
                    "total_revenue": 2500,
                    "status": "Planned",
                    "items": [{"id": item1, "item_name": "Steel", "quantity": 10, "unit": "kg"}],
                },
            },
        )
        assert r1.status_code == 200, r1.text
        assert r1.json()["version"] == 1
        assert db.trips[trip_id]["pickup_company_id"] == str(PICKUP_CO)
        assert db.trips[trip_id]["destination_company_id"] == str(DEST_CO)

        # 2. Update pickup/destination contact & location fields, omitting company IDs
        r2 = client.post(
            "/api/v1/driver/sync/upsert",
            json={
                "entity_type": "trip",
                "data": {
                    "id": trip_id,
                    "version": 1,
                    "pickup_location": "New Pickup Rd",
                    "pickup_contact_name": "Suresh",
                    "pickup_phone": "9111111111",
                    "destination_location": "New Drop Rd",
                    "destination_contact_name": "Karthik",
                    "destination_phone": "9222222222",
                    "status": "Completed",
                },
            },
        )
        assert r2.status_code == 200, r2.text
        assert r2.json()["version"] == 2
        stored = db.trips[trip_id]
        # Company IDs preserved even when omitted by older client payload
        assert stored["pickup_company_id"] == str(PICKUP_CO)
        assert stored["destination_company_id"] == str(DEST_CO)
        assert stored["pickup_location"] == "New Pickup Rd"
        assert stored["pickup_contact_name"] == "Suresh"
        assert stored["pickup_phone"] == "9111111111"
        assert stored["destination_location"] == "New Drop Rd"
        assert stored["destination_contact_name"] == "Karthik"
        assert stored["destination_phone"] == "9222222222"
    finally:
        _clear_overrides()


def test_payment_insert_and_update_preserves_company_id():
    db = _FakeSyncDB()
    client = _make_client(db)
    try:
        trip_id = str(uuid.uuid4())
        pay_id = str(uuid.uuid4())
        r1 = client.post(
            "/api/v1/driver/sync/upsert",
            json={
                "entity_type": "payment",
                "data": {
                    "id": pay_id,
                    "trip_id": trip_id,
                    "company_id": str(PICKUP_CO),
                    "payment_date": "2027-01-01",
                    "amount": 1500,
                    "payment_method": "UPI",
                    "reference_no": "UPI-001",
                },
            },
        )
        assert r1.status_code == 200, r1.text
        assert db.payments[pay_id]["company_id"] == str(PICKUP_CO)

        # Partial update omitting company_id preserves existing relationship
        r2 = client.post(
            "/api/v1/driver/sync/upsert",
            json={
                "entity_type": "payment",
                "data": {
                    "id": pay_id,
                    "version": 1,
                    "amount": 1800,
                    "payment_method": "Bank Transfer",
                },
            },
        )
        assert r2.status_code == 200, r2.text
        assert r2.json()["version"] == 2
        assert db.payments[pay_id]["company_id"] == str(PICKUP_CO)
        assert db.payments[pay_id]["amount"] == 1800
    finally:
        _clear_overrides()


def test_soft_deletion_propagation_for_entities_and_removed_trip_items():
    db = _FakeSyncDB()
    client = _make_client(db)
    try:
        del_ts = "2027-01-01T12:30:00+00:00"
        for et, extra in (
            ("company", {"name": "Co A"}),
            ("customer", {"customer_name": "Cust A"}),
            ("payment", {"trip_id": str(uuid.uuid4()), "payment_date": "2027-01-01", "amount": 500}),
            ("fuel_record", {"purchase_date": "2027-01-01", "fuel_station": "BP", "litres": 10, "price_per_litre": 95}),
            ("expense", {"expense_date": "2027-01-01", "category": "Repairs", "description": "Bolt", "amount": 200}),
        ):
            rec_id = str(uuid.uuid4())
            assert client.post("/api/v1/driver/sync/upsert", json={"entity_type": et, "data": {"id": rec_id, **extra}}).status_code == 200
            r_del = client.post("/api/v1/driver/sync/upsert", json={"entity_type": et, "data": {"id": rec_id, "version": 1, "deleted_at": del_ts}})
            assert r_del.status_code == 200, r_del.text
            assert r_del.json()["deleted_at"] is not None

        # Removed trip item is soft-deleted, kept item remains active
        trip_id = str(uuid.uuid4())
        item_keep = str(uuid.uuid4())
        item_drop = str(uuid.uuid4())
        r_trip = client.post(
            "/api/v1/driver/sync/upsert",
            json={
                "entity_type": "trip",
                "data": {
                    "id": trip_id,
                    "trip_code": "TRP-ITEM-1",
                    "trip_date": "2027-01-01",
                    "items": [
                        {"id": item_keep, "item_name": "Boxes", "quantity": 5, "unit": "pcs"},
                        {"id": item_drop, "item_name": "Pipes", "quantity": 2, "unit": "pcs"},
                    ],
                },
            },
        )
        assert r_trip.status_code == 200
        r_trip2 = client.post(
            "/api/v1/driver/sync/upsert",
            json={
                "entity_type": "trip",
                "data": {
                    "id": trip_id,
                    "version": 1,
                    "items": [
                        {"id": item_keep, "item_name": "Boxes", "quantity": 6, "unit": "pcs"},
                    ],
                },
            },
        )
        assert r_trip2.status_code == 200
        assert db.trip_items[item_keep]["deleted_at"] is None
        assert db.trip_items[item_keep]["quantity"] == 6
        assert db.trip_items[item_drop]["deleted_at"] is not None
    finally:
        _clear_overrides()


def test_invalid_uuid_returns_422():
    db = _FakeSyncDB()
    client = _make_client(db)
    try:
        for payload in (
            {"entity_type": "trip", "data": {"id": "not-a-uuid"}},
            {"entity_type": "trip", "data": {"id": str(uuid.uuid4()), "pickup_company_id": "bad-id"}},
            {"entity_type": "payment", "data": {"id": str(uuid.uuid4()), "trip_id": "bad-trip-id"}},
            {
                "entity_type": "trip",
                "data": {
                    "id": str(uuid.uuid4()),
                    "items": [{"id": "bad-item", "item_name": "Wood", "quantity": 1, "unit": "kg"}],
                },
            },
        ):
            r = client.post("/api/v1/driver/sync/upsert", json=payload)
            assert r.status_code == 422, f"Expected 422 for {payload}, got {r.status_code}: {r.text}"
    finally:
        _clear_overrides()


def test_concurrent_stale_update_returns_409_conflict():
    db = _FakeSyncDB()
    client = _make_client(db)
    try:
        trip_id = str(uuid.uuid4())
        r1 = client.post(
            "/api/v1/driver/sync/upsert",
            json={"entity_type": "trip", "data": {"id": trip_id, "trip_code": "TRP-OCC-1", "trip_date": "2027-01-01", "base_charge": 1000}},
        )
        assert r1.status_code == 200
        assert r1.json()["version"] == 1

        # Device A advances record from v1 -> v2
        r2 = client.post(
            "/api/v1/driver/sync/upsert",
            json={"entity_type": "trip", "data": {"id": trip_id, "version": 1, "base_charge": 1500}},
        )
        assert r2.status_code == 200
        assert r2.json()["version"] == 2

        # Device B submits stale v1 -> HTTP 409, server value 1500 preserved!
        r_stale = client.post(
            "/api/v1/driver/sync/upsert",
            json={"entity_type": "trip", "data": {"id": trip_id, "version": 1, "base_charge": 999}},
        )
        assert r_stale.status_code == 409, r_stale.text
        detail = r_stale.json()["detail"]
        assert detail["code"] == "version_conflict"
        assert detail["client_version"] == 1
        assert detail["server_version"] == 2
        assert detail["server_record"]["base_charge"] == 1500
        assert db.trips[trip_id]["base_charge"] == 1500
    finally:
        _clear_overrides()


def test_cross_tenant_overwrite_is_rejected_with_403():
    db = _FakeSyncDB()
    foreign_id = str(uuid.uuid4())
    db.companies[foreign_id] = {
        "id": foreign_id,
        "business_id": str(OTHER_BIZ_ID),
        "name": "Other Fleet Co",
        "version": 1,
        "updated_at": NOW,
        "deleted_at": None,
    }
    client = _make_client(db)
    try:
        r = client.post(
            "/api/v1/driver/sync/upsert",
            json={"entity_type": "company", "data": {"id": foreign_id, "name": "Hijacked"}},
        )
        assert r.status_code == 403, r.text
        assert db.companies[foreign_id]["name"] == "Other Fleet Co"
    finally:
        _clear_overrides()


def test_missing_version_update_logs_structured_warning(caplog):
    db = _FakeSyncDB()
    client = _make_client(db)
    try:
        trip_id = str(uuid.uuid4())
        r1 = client.post(
            "/api/v1/driver/sync/upsert",
            json={
                "entity_type": "trip",
                "data": {"id": trip_id, "trip_code": "TRP-LEGACY-1", "trip_date": "2027-01-01", "base_charge": 1000},
            },
        )
        assert r1.status_code == 200

        with caplog.at_level("WARNING", logger="tempotrack.driver.sync"):
            r2 = client.post(
                "/api/v1/driver/sync/upsert",
                json={"entity_type": "trip", "data": {"id": trip_id, "base_charge": 1200}},
            )
        assert r2.status_code == 200
        assert r2.json()["version"] == 2
        assert any(
            "driver_sync_missing_client_version" in rec.message
            and f"id={trip_id}" in rec.message
            and "server_version=1" in rec.message
            for rec in caplog.records
        ), [rec.message for rec in caplog.records]
    finally:
        _clear_overrides()


def test_retry_with_matching_version_does_not_duplicate_records():
    db = _FakeSyncDB()
    client = _make_client(db)
    try:
        trip_id = str(uuid.uuid4())
        r1 = client.post(
            "/api/v1/driver/sync/upsert",
            json={"entity_type": "trip", "data": {"id": trip_id, "trip_code": "TRP-RETRY-1", "trip_date": "2027-01-01", "base_charge": 1000}},
        )
        assert r1.status_code == 200
        assert len(db.trips) == 1

        r2 = client.post(
            "/api/v1/driver/sync/upsert",
            json={"entity_type": "trip", "data": {"id": trip_id, "version": 1, "base_charge": 1100}},
        )
        assert r2.status_code == 200
        assert r2.json()["version"] == 2
        assert len(db.trips) == 1
        assert db.trips[trip_id]["base_charge"] == 1100
    finally:
        _clear_overrides()
