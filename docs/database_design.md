# TempoTrack — Database Design & ER Diagram

> **Status:** Design blueprint prepared in Phase 1. Actual SQL migrations, RLS policies, and database functions will be created and tested in **Phase 2**.

## Entity-Relationship Diagram

```mermaid
erDiagram
    businesses ||--o{ business_members : "has"
    profiles ||--o{ business_members : "belongs to"
    businesses ||--o{ vehicles : "owns"
    businesses ||--o{ companies : "transacts with"
    businesses ||--o{ trips : "operates"
    businesses ||--o{ payments : "receives"
    businesses ||--o{ fuel_records : "purchases"
    businesses ||--o{ expenses : "incurs"
    businesses ||--o{ attachments : "stores"
    businesses ||--o{ audit_logs : "records"

    vehicles ||--o{ trips : "assigned to"
    vehicles ||--o{ fuel_records : "refueled"
    vehicles ||--o{ expenses : "maintained"

    companies ||--o{ trips : "pickup_company"
    companies ||--o{ trips : "destination_company"
    companies ||--o{ payments : "pays"

    trips ||--o{ trip_items : "carries"
    trips ||--o{ payments : "settled by"

    trips {
        uuid id PK
        uuid business_id FK
        uuid vehicle_id FK
        text trip_code UK
        date trip_date
        time start_time
        uuid pickup_company_id FK
        text pickup_location
        uuid destination_company_id FK
        text destination_location
        numeric distance_km
        numeric start_odometer
        numeric end_odometer
        numeric base_charge
        numeric additional_charge
        numeric total_revenue
        text status
        text notes
        int version
        timestamptz created_at
        timestamptz updated_at
        timestamptz deleted_at
        uuid created_by FK
        uuid updated_by FK
    }

    trip_items {
        uuid id PK
        uuid trip_id FK
        text item_name
        numeric quantity
        text unit
        text notes
        timestamptz created_at
        timestamptz updated_at
        timestamptz deleted_at
    }

    payments {
        uuid id PK
        uuid business_id FK
        uuid trip_id FK
        uuid company_id FK
        date payment_date
        numeric amount
        text payment_method
        text reference_no
        text notes
        int version
        timestamptz created_at
        timestamptz updated_at
        timestamptz deleted_at
    }

    companies {
        uuid id PK
        uuid business_id FK
        text name
        text contact_person
        text phone
        text address
        text location
        text notes
        int version
        timestamptz created_at
        timestamptz updated_at
        timestamptz deleted_at
    }

    fuel_records {
        uuid id PK
        uuid business_id FK
        uuid vehicle_id FK
        date purchase_date
        text fuel_station
        numeric litres
        numeric price_per_litre
        numeric total_amount
        numeric odometer_reading
        text payment_method
        text notes
        int version
        timestamptz created_at
        timestamptz updated_at
        timestamptz deleted_at
    }

    expenses {
        uuid id PK
        uuid business_id FK
        uuid vehicle_id FK
        date expense_date
        text category
        text description
        text vendor
        numeric amount
        text payment_method
        text notes
        int version
        timestamptz created_at
        timestamptz updated_at
        timestamptz deleted_at
    }

    attachments {
        uuid id PK
        uuid business_id FK
        text entity_type
        uuid entity_id
        text storage_path
        text mime_type
        bigint file_size
        timestamptz created_at
    }

    audit_logs {
        uuid id PK
        uuid business_id FK
        text entity_type
        uuid entity_id
        text action
        jsonb old_data
        jsonb new_data
        uuid actor_id FK
        timestamptz created_at
    }

    profiles {
        uuid id PK
        text full_name
        text phone
        text preferred_language
        timestamptz created_at
        timestamptz updated_at
    }

    businesses {
        uuid id PK
        text name
        text currency
        text location
        timestamptz created_at
        timestamptz updated_at
    }

    business_members {
        uuid id PK
        uuid business_id FK
        uuid user_id FK
        text role
        boolean is_active
        timestamptz created_at
    }

    vehicles {
        uuid id PK
        uuid business_id FK
        text registration_no
        text vehicle_name
        text fuel_type
        boolean is_active
        timestamptz created_at
    }
```

## Core Constraints & Standards
- **Primary keys:** UUID v4 (safe for offline generation on Android).
- **Money & distances:** `NUMERIC(12, 2)` — never `FLOAT` or `DOUBLE`.
- **Timestamps:** `TIMESTAMPTZ` in UTC (`created_at`, `updated_at`, `deleted_at`).
- **Soft deletion:** Important financial records are soft-deleted via `deleted_at`, never hard-deleted.
- **Optimistic locking:** `version INTEGER NOT NULL DEFAULT 1` incremented on every update to detect offline/online conflicts.
