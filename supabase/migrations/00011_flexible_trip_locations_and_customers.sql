-- =============================================================================
-- TempoTrack V1 — Migration 00011: Flexible Trip Locations & Customer Directory
-- Safe, Backward-Compatible, Forward-Only & Idempotent
--
-- Supports:
--   * Independent pickup & destination types: company | house | shop | warehouse
--   * Saved reusable customers (individual | business) owned by owner_user_id
--   * One-time customers stored purely as trip-level snapshots
--   * Full compatibility with legacy pickup_company_id / destination_company_id
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Driver-Owned Saved Customer Directory
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.customers (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_user_id   UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  customer_type   TEXT NOT NULL DEFAULT 'individual' CHECK (customer_type IN ('individual', 'business')),
  customer_name   TEXT NOT NULL CHECK (char_length(trim(customer_name)) >= 2),
  phone           TEXT,
  alternate_phone TEXT,
  email           TEXT,
  address         TEXT,
  notes           TEXT,
  version         INTEGER NOT NULL DEFAULT 1,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  deleted_at      TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_customers_owner ON public.customers(owner_user_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_customers_name ON public.customers(owner_user_id, lower(customer_name)) WHERE deleted_at IS NULL;

DROP TRIGGER IF EXISTS trg_customers_updated_at ON public.customers;
CREATE TRIGGER trg_customers_updated_at
  BEFORE UPDATE ON public.customers
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at_and_version();

-- Enforce Admin read-only on driver-owned customers
DROP TRIGGER IF EXISTS trg_customers_block_admin_write ON public.customers;
CREATE TRIGGER trg_customers_block_admin_write
  BEFORE INSERT OR UPDATE OR DELETE ON public.customers
  FOR EACH ROW EXECUTE FUNCTION public.block_main_admin_financial_write();

ALTER TABLE public.customers ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Drivers view own customers or admin views all" ON public.customers;
CREATE POLICY "Drivers view own customers or admin views all"
  ON public.customers FOR SELECT
  USING (public.is_main_admin() OR owner_user_id = auth.uid());

DROP POLICY IF EXISTS "Drivers insert own customers" ON public.customers;
CREATE POLICY "Drivers insert own customers"
  ON public.customers FOR INSERT
  WITH CHECK (owner_user_id = auth.uid() AND public.is_active_user() AND NOT public.is_main_admin());

DROP POLICY IF EXISTS "Drivers update own customers" ON public.customers;
CREATE POLICY "Drivers update own customers"
  ON public.customers FOR UPDATE
  USING (owner_user_id = auth.uid() AND public.is_active_user() AND NOT public.is_main_admin())
  WITH CHECK (owner_user_id = auth.uid() AND NOT public.is_main_admin());

-- -----------------------------------------------------------------------------
-- 2. Extend public.trips with flexible location types, snapshots & category
--    Keep legacy pickup_company_id / destination_company_id intact!
-- -----------------------------------------------------------------------------
ALTER TABLE public.trips
  ALTER COLUMN pickup_company_id DROP NOT NULL,
  ALTER COLUMN destination_company_id DROP NOT NULL;

ALTER TABLE public.trips
  ADD COLUMN IF NOT EXISTS trip_category TEXT NOT NULL DEFAULT 'Industrial Goods Transport'
    CHECK (trip_category IN (
      'Industrial Goods Transport',
      'House Shifting',
      'Furniture Delivery',
      'Commercial Delivery',
      'Warehouse Transport',
      'Other'
    )),
  -- Pickup location snapshot
  ADD COLUMN IF NOT EXISTS pickup_location_type TEXT NOT NULL DEFAULT 'company'
    CHECK (pickup_location_type IN ('company', 'house', 'shop', 'warehouse')),
  ADD COLUMN IF NOT EXISTS pickup_customer_id UUID REFERENCES public.customers(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS pickup_location_name TEXT,
  ADD COLUMN IF NOT EXISTS pickup_address TEXT,
  ADD COLUMN IF NOT EXISTS pickup_contact_name TEXT,
  ADD COLUMN IF NOT EXISTS pickup_phone TEXT,
  -- Destination location snapshot
  ADD COLUMN IF NOT EXISTS destination_location_type TEXT NOT NULL DEFAULT 'company'
    CHECK (destination_location_type IN ('company', 'house', 'shop', 'warehouse')),
  ADD COLUMN IF NOT EXISTS destination_customer_id UUID REFERENCES public.customers(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS destination_location_name TEXT,
  ADD COLUMN IF NOT EXISTS destination_address TEXT,
  ADD COLUMN IF NOT EXISTS destination_contact_name TEXT,
  ADD COLUMN IF NOT EXISTS destination_phone TEXT;

CREATE INDEX IF NOT EXISTS idx_trips_category ON public.trips(trip_category) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_trips_pickup_type ON public.trips(pickup_location_type) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_trips_dest_type ON public.trips(destination_location_type) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_trips_pickup_customer ON public.trips(pickup_customer_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_trips_dest_customer ON public.trips(destination_customer_id) WHERE deleted_at IS NULL;

-- -----------------------------------------------------------------------------
-- 3. Update cross-business trip trigger to allow NULL company IDs on residential
--    / one-time trips AND validate customer ownership matches driver_id!
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.enforce_same_business_trip_refs()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.pickup_company_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.companies
     WHERE id = NEW.pickup_company_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Pickup company does not belong to the specified business.';
  END IF;

  IF NEW.destination_company_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.companies
     WHERE id = NEW.destination_company_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Destination company does not belong to the specified business.';
  END IF;

  IF NEW.vehicle_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.vehicles
     WHERE id = NEW.vehicle_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Vehicle does not belong to the specified business.';
  END IF;

  IF NEW.pickup_customer_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.customers
     WHERE id = NEW.pickup_customer_id
       AND (NEW.driver_id IS NULL OR owner_user_id = NEW.driver_id)
  ) THEN
    RAISE EXCEPTION 'Pickup customer does not belong to this driver.';
  END IF;

  IF NEW.destination_customer_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.customers
     WHERE id = NEW.destination_customer_id
       AND (NEW.driver_id IS NULL OR owner_user_id = NEW.driver_id)
  ) THEN
    RAISE EXCEPTION 'Destination customer does not belong to this driver.';
  END IF;

  RETURN NEW;
END;
$$;
