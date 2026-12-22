-- =============================================================================
-- TempoTrack — Migration 00001: Initial Relational Schema
-- Engine: PostgreSQL (Supabase Free Tier)
-- Rules:
--   * UUID primary keys for offline-first Android sync
--   * NUMERIC(12,2) for ALL monetary & distance figures (never FLOAT/DOUBLE)
--   * TIMESTAMPTZ for all timestamps (UTC)
--   * Soft deletion via deleted_at on business/financial tables
--   * Optimistic locking via version INTEGER for conflict detection
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- -----------------------------------------------------------------------------
-- Utility trigger: auto-update updated_at and increment version on UPDATE
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_updated_at_and_version()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := NOW();
  IF TG_OP = 'UPDATE' THEN
    -- Preserve client-provided conflict check if needed; always advance version
    NEW.version := COALESCE(OLD.version, 0) + 1;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.handle_updated_at()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.updated_at := NOW();
  RETURN NEW;
END;
$$;

-- -----------------------------------------------------------------------------
-- 1. profiles (linked 1:1 to auth.users)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.profiles (
  id                  UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name           TEXT NOT NULL DEFAULT '',
  phone               TEXT,
  preferred_language  TEXT NOT NULL DEFAULT 'en' CHECK (preferred_language IN ('en', 'ta')),
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TRIGGER trg_profiles_updated_at
  BEFORE UPDATE ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- -----------------------------------------------------------------------------
-- 2. businesses
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.businesses (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name        TEXT NOT NULL CHECK (char_length(trim(name)) >= 2),
  currency    TEXT NOT NULL DEFAULT 'INR' CHECK (currency = 'INR'),
  location    TEXT NOT NULL DEFAULT 'Tamil Nadu, India',
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at  TIMESTAMPTZ
);

CREATE TRIGGER trg_businesses_updated_at
  BEFORE UPDATE ON public.businesses
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- -----------------------------------------------------------------------------
-- 3. business_members (multi-user RBAC per business)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.business_members (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  user_id     UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  role        TEXT NOT NULL CHECK (role IN ('owner', 'admin', 'driver')),
  is_active   BOOLEAN NOT NULL DEFAULT TRUE,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (business_id, user_id)
);

CREATE INDEX idx_business_members_user ON public.business_members(user_id) WHERE is_active = TRUE;
CREATE INDEX idx_business_members_business ON public.business_members(business_id) WHERE is_active = TRUE;

CREATE TRIGGER trg_business_members_updated_at
  BEFORE UPDATE ON public.business_members
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- -----------------------------------------------------------------------------
-- 4. vehicles (supports single mini-tempo now, multiple in future)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.vehicles (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  registration_no TEXT NOT NULL,
  vehicle_name    TEXT NOT NULL,
  fuel_type       TEXT NOT NULL DEFAULT 'Diesel' CHECK (fuel_type IN ('Diesel', 'Petrol', 'CNG', 'Electric')),
  is_active       BOOLEAN NOT NULL DEFAULT TRUE,
  version         INTEGER NOT NULL DEFAULT 1,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at      TIMESTAMPTZ
);

CREATE UNIQUE INDEX uq_vehicles_business_reg
  ON public.vehicles(business_id, upper(trim(registration_no)))
  WHERE deleted_at IS NULL;

CREATE TRIGGER trg_vehicles_updated_at
  BEFORE UPDATE ON public.vehicles
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at_and_version();

-- -----------------------------------------------------------------------------
-- 5. companies (pickup / destination / paying companies)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.companies (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  name            TEXT NOT NULL CHECK (char_length(trim(name)) >= 2),
  contact_person  TEXT,
  phone           TEXT,
  address         TEXT,
  location        TEXT,
  notes           TEXT,
  version         INTEGER NOT NULL DEFAULT 1,
  created_by      UUID REFERENCES auth.users(id),
  updated_by      UUID REFERENCES auth.users(id),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at      TIMESTAMPTZ
);

-- Prevent duplicate active company names within the same business (case-insensitive)
CREATE UNIQUE INDEX uq_companies_business_name
  ON public.companies(business_id, lower(trim(name)))
  WHERE deleted_at IS NULL;

CREATE INDEX idx_companies_business ON public.companies(business_id) WHERE deleted_at IS NULL;

CREATE TRIGGER trg_companies_updated_at
  BEFORE UPDATE ON public.companies
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at_and_version();

-- -----------------------------------------------------------------------------
-- 6. trips
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.trips (
  id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id             UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  vehicle_id              UUID REFERENCES public.vehicles(id),
  trip_code               TEXT NOT NULL CHECK (char_length(trim(trip_code)) >= 3),
  trip_date               DATE NOT NULL,
  start_time              TIME,
  pickup_company_id       UUID NOT NULL REFERENCES public.companies(id),
  pickup_location         TEXT,
  destination_company_id  UUID NOT NULL REFERENCES public.companies(id),
  destination_location    TEXT,
  distance_km             NUMERIC(10, 2) NOT NULL DEFAULT 0 CHECK (distance_km >= 0),
  start_odometer          NUMERIC(12, 2) CHECK (start_odometer IS NULL OR start_odometer >= 0),
  end_odometer            NUMERIC(12, 2) CHECK (end_odometer IS NULL OR end_odometer >= 0),
  base_charge             NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (base_charge >= 0),
  additional_charge       NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (additional_charge >= 0),
  total_revenue           NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (total_revenue >= 0),
  status                  TEXT NOT NULL DEFAULT 'Planned' CHECK (status IN ('Planned', 'In Progress', 'Completed', 'Cancelled')),
  notes                   TEXT,
  version                 INTEGER NOT NULL DEFAULT 1,
  created_by              UUID REFERENCES auth.users(id),
  updated_by              UUID REFERENCES auth.users(id),
  created_at              TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at              TIMESTAMPTZ,
  CONSTRAINT chk_trip_odometer CHECK (
    start_odometer IS NULL OR end_odometer IS NULL OR end_odometer >= start_odometer
  )
);

-- Prevent duplicate active trip codes inside the same business
CREATE UNIQUE INDEX uq_trips_business_code
  ON public.trips(business_id, upper(trim(trip_code)))
  WHERE deleted_at IS NULL;

CREATE INDEX idx_trips_business_date ON public.trips(business_id, trip_date DESC) WHERE deleted_at IS NULL;
CREATE INDEX idx_trips_status ON public.trips(business_id, status) WHERE deleted_at IS NULL;
CREATE INDEX idx_trips_pickup_company ON public.trips(pickup_company_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_trips_dest_company ON public.trips(destination_company_id) WHERE deleted_at IS NULL;

CREATE TRIGGER trg_trips_updated_at
  BEFORE UPDATE ON public.trips
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at_and_version();

-- -----------------------------------------------------------------------------
-- 7. trip_items (multiple goods items per trip)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.trip_items (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  trip_id     UUID NOT NULL REFERENCES public.trips(id) ON DELETE CASCADE,
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  item_name   TEXT NOT NULL CHECK (char_length(trim(item_name)) >= 1),
  quantity    NUMERIC(12, 3) NOT NULL CHECK (quantity > 0),
  unit        TEXT NOT NULL DEFAULT 'kg',
  notes       TEXT,
  version     INTEGER NOT NULL DEFAULT 1,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at  TIMESTAMPTZ
);

CREATE INDEX idx_trip_items_trip ON public.trip_items(trip_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_trip_items_business ON public.trip_items(business_id) WHERE deleted_at IS NULL;

CREATE TRIGGER trg_trip_items_updated_at
  BEFORE UPDATE ON public.trip_items
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at_and_version();

-- -----------------------------------------------------------------------------
-- 8. payments (supports partial & multiple instalments per trip)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.payments (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  trip_id         UUID NOT NULL REFERENCES public.trips(id),
  company_id      UUID NOT NULL REFERENCES public.companies(id),
  payment_date    DATE NOT NULL,
  amount          NUMERIC(12, 2) NOT NULL CHECK (amount > 0),
  payment_method  TEXT NOT NULL CHECK (payment_method IN ('Cash', 'UPI', 'Bank Transfer', 'Other')),
  reference_no    TEXT,
  notes           TEXT,
  version         INTEGER NOT NULL DEFAULT 1,
  created_by      UUID REFERENCES auth.users(id),
  updated_by      UUID REFERENCES auth.users(id),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at      TIMESTAMPTZ
);

CREATE INDEX idx_payments_business_date ON public.payments(business_id, payment_date DESC) WHERE deleted_at IS NULL;
CREATE INDEX idx_payments_trip ON public.payments(trip_id) WHERE deleted_at IS NULL;
CREATE INDEX idx_payments_company ON public.payments(company_id) WHERE deleted_at IS NULL;

CREATE TRIGGER trg_payments_updated_at
  BEFORE UPDATE ON public.payments
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at_and_version();

-- -----------------------------------------------------------------------------
-- 9. fuel_records (diesel purchases — distinct from assumed consumption)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.fuel_records (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id       UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  vehicle_id        UUID REFERENCES public.vehicles(id),
  purchase_date     DATE NOT NULL,
  fuel_station      TEXT NOT NULL,
  litres            NUMERIC(10, 3) NOT NULL CHECK (litres > 0),
  price_per_litre   NUMERIC(10, 2) NOT NULL CHECK (price_per_litre > 0),
  total_amount      NUMERIC(12, 2) NOT NULL CHECK (total_amount >= 0),
  odometer_reading  NUMERIC(12, 2) CHECK (odometer_reading IS NULL OR odometer_reading >= 0),
  payment_method    TEXT NOT NULL DEFAULT 'Cash' CHECK (payment_method IN ('Cash', 'UPI', 'Bank Transfer', 'Other')),
  notes             TEXT,
  version           INTEGER NOT NULL DEFAULT 1,
  created_by        UUID REFERENCES auth.users(id),
  updated_by        UUID REFERENCES auth.users(id),
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at        TIMESTAMPTZ
);

CREATE INDEX idx_fuel_business_date ON public.fuel_records(business_id, purchase_date DESC) WHERE deleted_at IS NULL;

CREATE TRIGGER trg_fuel_records_updated_at
  BEFORE UPDATE ON public.fuel_records
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at_and_version();

-- -----------------------------------------------------------------------------
-- 10. expenses (vehicle maintenance & other operating expenses)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.expenses (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  vehicle_id      UUID REFERENCES public.vehicles(id),
  expense_date    DATE NOT NULL,
  category        TEXT NOT NULL CHECK (category IN (
    'Vehicle Servicing',
    'Engine Oil',
    'Tyre Replacement',
    'Repairs',
    'Spare Parts',
    'Insurance',
    'Permits & Tolls',
    'Washing',
    'Other'
  )),
  description     TEXT NOT NULL CHECK (char_length(trim(description)) >= 2),
  vendor          TEXT,
  amount          NUMERIC(12, 2) NOT NULL CHECK (amount > 0),
  payment_method  TEXT NOT NULL DEFAULT 'Cash' CHECK (payment_method IN ('Cash', 'UPI', 'Bank Transfer', 'Other')),
  notes           TEXT,
  version         INTEGER NOT NULL DEFAULT 1,
  created_by      UUID REFERENCES auth.users(id),
  updated_by      UUID REFERENCES auth.users(id),
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at      TIMESTAMPTZ
);

CREATE INDEX idx_expenses_business_date ON public.expenses(business_id, expense_date DESC) WHERE deleted_at IS NULL;
CREATE INDEX idx_expenses_category ON public.expenses(business_id, category) WHERE deleted_at IS NULL;

CREATE TRIGGER trg_expenses_updated_at
  BEFORE UPDATE ON public.expenses
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at_and_version();

-- -----------------------------------------------------------------------------
-- 11. attachments (metadata for receipts stored in private Supabase Storage)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.attachments (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id   UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  entity_type   TEXT NOT NULL CHECK (entity_type IN ('trip', 'payment', 'fuel_record', 'expense')),
  entity_id     UUID NOT NULL,
  storage_path  TEXT NOT NULL,
  mime_type     TEXT NOT NULL,
  file_size     BIGINT NOT NULL CHECK (file_size > 0),
  uploaded_by   UUID REFERENCES auth.users(id),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at    TIMESTAMPTZ
);

CREATE INDEX idx_attachments_entity ON public.attachments(entity_type, entity_id) WHERE deleted_at IS NULL;

-- -----------------------------------------------------------------------------
-- 12. audit_logs (immutable history of financial & master data changes)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.audit_logs (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  entity_type TEXT NOT NULL,
  entity_id   UUID NOT NULL,
  action      TEXT NOT NULL CHECK (action IN ('INSERT', 'UPDATE', 'SOFT_DELETE', 'CONFLICT_RESOLVED')),
  old_data    JSONB,
  new_data    JSONB,
  actor_id    UUID REFERENCES auth.users(id),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_audit_logs_business_time ON public.audit_logs(business_id, created_at DESC);
CREATE INDEX idx_audit_logs_entity ON public.audit_logs(entity_type, entity_id);
