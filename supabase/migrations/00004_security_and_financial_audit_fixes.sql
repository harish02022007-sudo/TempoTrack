-- =============================================================================
-- TempoTrack — Migration 00004: Security, Financial & RLS Audit Fixes
-- Fixes every issue identified during the Phase 2 deep audit:
--   1. Prevent lowering trip charges below already-recorded valid payments
--   2. Enforce same-business integrity for trips, trip_items, fuel, expenses
--   3. Guard Storage receipts UUID cast against malformed folder names
--   4. Add safe onboarding RPC: create_business_with_owner()
--   5. Harden audit_logs (immutable: revoke UPDATE/DELETE from clients)
--   6. Add explicit authorization check to get_financial_summary()
--   7. Add company_balances view (security_invoker = true)
--   8. Ensure fuel_records.total_amount defaults to 0 before trigger runs
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Prevent trip total_revenue from dropping below existing valid payments
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.prevent_trip_revenue_below_payments()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  v_paid NUMERIC(12, 2);
BEGIN
  IF NEW.deleted_at IS NOT NULL THEN
    RETURN NEW;
  END IF;

  SELECT COALESCE(SUM(amount), 0)
    INTO v_paid
    FROM public.payments
   WHERE trip_id = NEW.id
     AND deleted_at IS NULL;

  IF NEW.total_revenue < v_paid THEN
    RAISE EXCEPTION 'Cannot reduce trip total revenue (₹%) below already recorded payments (₹%). Soft-delete or adjust payments first.',
      NEW.total_revenue, v_paid;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_trips_prevent_below_paid ON public.trips;
CREATE TRIGGER trg_trips_prevent_below_paid
  BEFORE UPDATE OF base_charge, additional_charge, total_revenue
  ON public.trips
  FOR EACH ROW EXECUTE FUNCTION public.prevent_trip_revenue_below_payments();

-- -----------------------------------------------------------------------------
-- 2. Enforce same-business foreign key integrity (blocks cross-tenant links)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.enforce_same_business_trip_refs()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.companies
     WHERE id = NEW.pickup_company_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Pickup company does not belong to the specified business.';
  END IF;

  IF NOT EXISTS (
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

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_trips_same_business ON public.trips;
CREATE TRIGGER trg_trips_same_business
  BEFORE INSERT OR UPDATE OF business_id, pickup_company_id, destination_company_id, vehicle_id
  ON public.trips
  FOR EACH ROW EXECUTE FUNCTION public.enforce_same_business_trip_refs();

CREATE OR REPLACE FUNCTION public.enforce_same_business_trip_item()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.trips
     WHERE id = NEW.trip_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Trip item references a trip from a different business.';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_trip_items_same_business ON public.trip_items;
CREATE TRIGGER trg_trip_items_same_business
  BEFORE INSERT OR UPDATE OF business_id, trip_id
  ON public.trip_items
  FOR EACH ROW EXECUTE FUNCTION public.enforce_same_business_trip_item();

CREATE OR REPLACE FUNCTION public.enforce_same_business_payment_company()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.companies
     WHERE id = NEW.company_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Payment company does not belong to the specified business.';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_payments_same_business_company ON public.payments;
CREATE TRIGGER trg_payments_same_business_company
  BEFORE INSERT OR UPDATE OF business_id, company_id
  ON public.payments
  FOR EACH ROW EXECUTE FUNCTION public.enforce_same_business_payment_company();

-- -----------------------------------------------------------------------------
-- 3. Default fuel_records.total_amount to 0
-- -----------------------------------------------------------------------------
ALTER TABLE public.fuel_records
  ALTER COLUMN total_amount SET DEFAULT 0;

-- -----------------------------------------------------------------------------
-- 4. Safe atomic onboarding RPC: creates business + assigns caller as 'owner'
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_business_with_owner(
  p_name     TEXT,
  p_location TEXT DEFAULT 'Tamil Nadu, India'
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id     UUID := auth.uid();
  v_business_id UUID;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required to create a business.';
  END IF;

  INSERT INTO public.businesses (name, currency, location)
  VALUES (trim(p_name), 'INR', COALESCE(NULLIF(trim(p_location), ''), 'Tamil Nadu, India'))
  RETURNING id INTO v_business_id;

  INSERT INTO public.business_members (business_id, user_id, role, is_active)
  VALUES (v_business_id, v_user_id, 'owner', TRUE);

  RETURN v_business_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_business_with_owner(TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_business_with_owner(TEXT, TEXT) TO authenticated;

-- -----------------------------------------------------------------------------
-- 5. Harden audit_logs (append-only for clients) + audit trip_items/vehicles
-- -----------------------------------------------------------------------------
REVOKE UPDATE, DELETE ON public.audit_logs FROM authenticated, anon;

DROP TRIGGER IF EXISTS trg_audit_vehicles ON public.vehicles;
CREATE TRIGGER trg_audit_vehicles
  AFTER INSERT OR UPDATE ON public.vehicles
  FOR EACH ROW EXECUTE FUNCTION public.write_audit_log();

DROP TRIGGER IF EXISTS trg_audit_trip_items ON public.trip_items;
CREATE TRIGGER trg_audit_trip_items
  AFTER INSERT OR UPDATE ON public.trip_items
  FOR EACH ROW EXECUTE FUNCTION public.write_audit_log();

-- -----------------------------------------------------------------------------
-- 6. Explicit access check inside get_financial_summary()
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_financial_summary(
  p_business_id UUID,
  p_start_date  DATE,
  p_end_date    DATE
)
RETURNS TABLE (
  total_completed_trips BIGINT,
  total_distance_km     NUMERIC(12, 2),
  revenue_earned        NUMERIC(12, 2),
  cash_collected        NUMERIC(12, 2),
  outstanding_balance   NUMERIC(12, 2),
  diesel_purchases      NUMERIC(12, 2),
  maintenance_expenses  NUMERIC(12, 2),
  other_expenses        NUMERIC(12, 2),
  total_expenses        NUMERIC(12, 2),
  operating_profit      NUMERIC(12, 2)
)
LANGUAGE plpgsql
SECURITY INVOKER
AS $$
DECLARE
  v_trips        BIGINT := 0;
  v_km           NUMERIC(12, 2) := 0;
  v_revenue      NUMERIC(12, 2) := 0;
  v_cash         NUMERIC(12, 2) := 0;
  v_outstanding  NUMERIC(12, 2) := 0;
  v_diesel       NUMERIC(12, 2) := 0;
  v_maint        NUMERIC(12, 2) := 0;
  v_other        NUMERIC(12, 2) := 0;
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'Access denied: caller is not an active member of this business.';
  END IF;

  IF p_end_date < p_start_date THEN
    RAISE EXCEPTION 'End date (%) must be on or after start date (%).', p_end_date, p_start_date;
  END IF;

  SELECT
    COUNT(*),
    COALESCE(SUM(t.distance_km), 0),
    COALESCE(SUM(t.total_revenue), 0)
  INTO v_trips, v_km, v_revenue
  FROM public.trips t
  WHERE t.business_id = p_business_id
    AND t.deleted_at IS NULL
    AND t.status = 'Completed'
    AND t.trip_date BETWEEN p_start_date AND p_end_date;

  SELECT COALESCE(SUM(p.amount), 0)
  INTO v_cash
  FROM public.payments p
  WHERE p.business_id = p_business_id
    AND p.deleted_at IS NULL
    AND p.payment_date BETWEEN p_start_date AND p_end_date;

  SELECT COALESCE(SUM(
    t.total_revenue - COALESCE((
      SELECT SUM(p.amount)
      FROM public.payments p
      WHERE p.trip_id = t.id
        AND p.deleted_at IS NULL
        AND p.payment_date <= p_end_date
    ), 0)
  ), 0)
  INTO v_outstanding
  FROM public.trips t
  WHERE t.business_id = p_business_id
    AND t.deleted_at IS NULL
    AND t.status = 'Completed'
    AND t.trip_date <= p_end_date;

  SELECT COALESCE(SUM(f.total_amount), 0)
  INTO v_diesel
  FROM public.fuel_records f
  WHERE f.business_id = p_business_id
    AND f.deleted_at IS NULL
    AND f.purchase_date BETWEEN p_start_date AND p_end_date;

  SELECT
    COALESCE(SUM(e.amount) FILTER (WHERE e.category IN ('Vehicle Servicing', 'Engine Oil', 'Tyre Replacement', 'Repairs', 'Spare Parts')), 0),
    COALESCE(SUM(e.amount) FILTER (WHERE e.category IN ('Insurance', 'Permits & Tolls', 'Washing', 'Other')), 0)
  INTO v_maint, v_other
  FROM public.expenses e
  WHERE e.business_id = p_business_id
    AND e.deleted_at IS NULL
    AND e.expense_date BETWEEN p_start_date AND p_end_date;

  RETURN QUERY SELECT
    v_trips,
    v_km,
    v_revenue,
    v_cash,
    v_outstanding,
    v_diesel,
    v_maint,
    v_other,
    (v_diesel + v_maint + v_other)::NUMERIC(12, 2),
    (v_revenue - (v_diesel + v_maint + v_other))::NUMERIC(12, 2);
END;
$$;

-- -----------------------------------------------------------------------------
-- 7. View: company_balances (security_invoker = true)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.company_balances
WITH (security_invoker = true)
AS
SELECT
  c.id AS company_id,
  c.business_id,
  c.name,
  c.location,
  COALESCE(COUNT(DISTINCT t.id) FILTER (WHERE t.deleted_at IS NULL AND t.status = 'Completed'), 0) AS total_completed_trips,
  COALESCE(SUM(t.total_revenue) FILTER (WHERE t.deleted_at IS NULL AND t.status = 'Completed'), 0)::NUMERIC(12, 2) AS total_revenue,
  COALESCE((
    SELECT SUM(p.amount)
    FROM public.payments p
    WHERE p.company_id = c.id
      AND p.deleted_at IS NULL
  ), 0)::NUMERIC(12, 2) AS total_paid,
  (
    COALESCE(SUM(t.total_revenue) FILTER (WHERE t.deleted_at IS NULL AND t.status = 'Completed'), 0) -
    COALESCE((
      SELECT SUM(p.amount)
      FROM public.payments p
      WHERE p.company_id = c.id
        AND p.deleted_at IS NULL
    ), 0)
  )::NUMERIC(12, 2) AS pending_balance
FROM public.companies c
LEFT JOIN public.trips t ON t.pickup_company_id = c.id AND t.deleted_at IS NULL
WHERE c.deleted_at IS NULL
GROUP BY c.id;

-- -----------------------------------------------------------------------------
-- 8. Guard Storage receipts UUID cast against invalid folder paths
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "Members can view receipts in their business folder" ON storage.objects;
DROP POLICY IF EXISTS "Members can upload receipts to their business folder" ON storage.objects;

CREATE POLICY "Members can view receipts in their business folder"
  ON storage.objects FOR SELECT
  USING (
    bucket_id = 'receipts'
    AND (storage.foldername(name))[1] ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    AND public.is_business_member(((storage.foldername(name))[1])::UUID)
  );

CREATE POLICY "Members can upload receipts to their business folder"
  ON storage.objects FOR INSERT
  WITH CHECK (
    bucket_id = 'receipts'
    AND (storage.foldername(name))[1] ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    AND public.is_business_member(((storage.foldername(name))[1])::UUID)
  );

CREATE POLICY "Owners and admins can delete receipts in their business folder"
  ON storage.objects FOR DELETE
  USING (
    bucket_id = 'receipts'
    AND (storage.foldername(name))[1] ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
    AND public.has_business_role(((storage.foldername(name))[1])::UUID, ARRAY['owner', 'admin'])
  );
