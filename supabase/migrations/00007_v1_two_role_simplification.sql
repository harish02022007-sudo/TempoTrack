-- =============================================================================
-- TempoTrack V1 — Migration 00007: Two-Role Simplification & DB Aggregates
-- Active V1 roles:
--   1. main_admin  — EXACTLY ONE platform-owner account (enforced by unique index)
--   2. driver      — Multiple registered driver accounts
--
-- V2 tables (businesses, business_members, invitations) are PRESERVED intact
-- for future Business Manager & Independent Owner expansion.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Enforce EXACTLY ONE Main Admin account at the PostgreSQL level
-- -----------------------------------------------------------------------------
CREATE UNIQUE INDEX IF NOT EXISTS uq_single_main_admin
  ON public.profiles(platform_role)
  WHERE platform_role = 'main_admin';

-- -----------------------------------------------------------------------------
-- 2. Harden public signup trigger: ALWAYS assign 'driver' (never trust metadata)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name, preferred_language, platform_role, is_active)
  VALUES (
    NEW.id,
    COALESCE(NULLIF(trim(NEW.raw_user_meta_data ->> 'full_name'), ''), split_part(NEW.email, '@', 1)),
    CASE WHEN (NEW.raw_user_meta_data ->> 'preferred_language') = 'ta' THEN 'ta' ELSE 'en' END,
    'driver',
    TRUE
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

-- -----------------------------------------------------------------------------
-- 3. Database-side V1 Main Admin Overview Aggregate RPC
--    Never caps rows at 200 — aggregates ALL records strictly inside PostgreSQL.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_v1_admin_overview(
  p_start_date DATE,
  p_end_date   DATE
)
RETURNS TABLE (
  total_drivers         BIGINT,
  active_drivers        BIGINT,
  inactive_drivers      BIGINT,
  total_vehicles        BIGINT,
  total_trips           BIGINT,
  completed_trips       BIGINT,
  total_distance_km     NUMERIC(14, 2),
  revenue_earned        NUMERIC(14, 2),
  cash_collected        NUMERIC(14, 2),
  outstanding_payments  NUMERIC(14, 2),
  diesel_purchases      NUMERIC(14, 2),
  maintenance_expenses  NUMERIC(14, 2),
  other_expenses        NUMERIC(14, 2),
  total_expenses        NUMERIC(14, 2),
  operating_profit      NUMERIC(14, 2)
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_total_drivers    BIGINT := 0;
  v_active_drivers   BIGINT := 0;
  v_inactive_drivers BIGINT := 0;
  v_total_vehicles   BIGINT := 0;
  v_total_trips      BIGINT := 0;
  v_completed_trips  BIGINT := 0;
  v_distance_km      NUMERIC(14, 2) := 0;
  v_revenue          NUMERIC(14, 2) := 0;
  v_cash             NUMERIC(14, 2) := 0;
  v_outstanding      NUMERIC(14, 2) := 0;
  v_diesel           NUMERIC(14, 2) := 0;
  v_maint            NUMERIC(14, 2) := 0;
  v_other            NUMERIC(14, 2) := 0;
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_main_admin() THEN
    RAISE EXCEPTION 'Forbidden: Only Main Admin can access platform-wide aggregates.';
  END IF;

  IF p_end_date < p_start_date THEN
    RAISE EXCEPTION 'End date (%) must be on or after start date (%).', p_end_date, p_start_date;
  END IF;

  SELECT
    COUNT(*),
    COUNT(*) FILTER (WHERE is_active = TRUE),
    COUNT(*) FILTER (WHERE is_active = FALSE)
  INTO v_total_drivers, v_active_drivers, v_inactive_drivers
  FROM public.profiles
  WHERE platform_role = 'driver';

  SELECT COUNT(*)
  INTO v_total_vehicles
  FROM public.vehicles
  WHERE deleted_at IS NULL;

  SELECT
    COUNT(*),
    COUNT(*) FILTER (WHERE status = 'Completed'),
    COALESCE(SUM(distance_km) FILTER (WHERE status = 'Completed'), 0),
    COALESCE(SUM(total_revenue) FILTER (WHERE status = 'Completed'), 0)
  INTO v_total_trips, v_completed_trips, v_distance_km, v_revenue
  FROM public.trips
  WHERE deleted_at IS NULL
    AND trip_date BETWEEN p_start_date AND p_end_date;

  SELECT COALESCE(SUM(amount), 0)
  INTO v_cash
  FROM public.payments
  WHERE deleted_at IS NULL
    AND payment_date BETWEEN p_start_date AND p_end_date;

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
  WHERE t.deleted_at IS NULL
    AND t.status = 'Completed'
    AND t.trip_date <= p_end_date;

  SELECT COALESCE(SUM(total_amount), 0)
  INTO v_diesel
  FROM public.fuel_records
  WHERE deleted_at IS NULL
    AND purchase_date BETWEEN p_start_date AND p_end_date;

  SELECT
    COALESCE(SUM(amount) FILTER (WHERE category IN ('Vehicle Servicing', 'Engine Oil', 'Tyre Replacement', 'Repairs', 'Spare Parts')), 0),
    COALESCE(SUM(amount) FILTER (WHERE category IN ('Insurance', 'Permits & Tolls', 'Washing', 'Other')), 0)
  INTO v_maint, v_other
  FROM public.expenses
  WHERE deleted_at IS NULL
    AND expense_date BETWEEN p_start_date AND p_end_date;

  RETURN QUERY SELECT
    v_total_drivers,
    v_active_drivers,
    v_inactive_drivers,
    v_total_vehicles,
    v_total_trips,
    v_completed_trips,
    v_distance_km,
    v_revenue,
    v_cash,
    v_outstanding,
    v_diesel,
    v_maint,
    v_other,
    (v_diesel + v_maint + v_other)::NUMERIC(14, 2),
    (v_revenue - (v_diesel + v_maint + v_other))::NUMERIC(14, 2);
END;
$$;

REVOKE ALL ON FUNCTION public.get_v1_admin_overview(DATE, DATE) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_v1_admin_overview(DATE, DATE) TO authenticated;

-- -----------------------------------------------------------------------------
-- 4. Driver-scoped overview RPC (only assigned vehicle(s) & own trips)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_driver_overview(
  p_start_date DATE,
  p_end_date   DATE
)
RETURNS TABLE (
  assigned_vehicle_reg  TEXT,
  assigned_vehicle_name TEXT,
  today_trips           BIGINT,
  today_revenue         NUMERIC(14, 2),
  period_trips          BIGINT,
  period_distance_km    NUMERIC(14, 2),
  period_revenue        NUMERIC(14, 2)
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_uid        UUID := auth.uid();
  v_veh_id     UUID;
  v_veh_reg    TEXT := NULL;
  v_veh_name   TEXT := NULL;
  v_t_trips    BIGINT := 0;
  v_t_rev      NUMERIC(14, 2) := 0;
  v_p_trips    BIGINT := 0;
  v_p_km       NUMERIC(14, 2) := 0;
  v_p_rev      NUMERIC(14, 2) := 0;
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Authentication required.';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'Account is inactive.';
  END IF;

  SELECT v.id, v.registration_no, v.vehicle_name
    INTO v_veh_id, v_veh_reg, v_veh_name
    FROM public.driver_vehicle_assignments dva
    JOIN public.vehicles v ON v.id = dva.vehicle_id AND v.deleted_at IS NULL
   WHERE dva.driver_id = v_uid
     AND dva.is_active = TRUE
   ORDER BY dva.assigned_at DESC
   LIMIT 1;

  IF v_veh_id IS NOT NULL THEN
    SELECT
      COUNT(*),
      COALESCE(SUM(total_revenue) FILTER (WHERE status = 'Completed'), 0)
    INTO v_t_trips, v_t_rev
    FROM public.trips
    WHERE deleted_at IS NULL
      AND vehicle_id = v_veh_id
      AND trip_date = CURRENT_DATE;

    SELECT
      COUNT(*) FILTER (WHERE status = 'Completed'),
      COALESCE(SUM(distance_km) FILTER (WHERE status = 'Completed'), 0),
      COALESCE(SUM(total_revenue) FILTER (WHERE status = 'Completed'), 0)
    INTO v_p_trips, v_p_km, v_p_rev
    FROM public.trips
    WHERE deleted_at IS NULL
      AND vehicle_id = v_veh_id
      AND trip_date BETWEEN p_start_date AND p_end_date;
  END IF;

  RETURN QUERY SELECT v_veh_reg, v_veh_name, v_t_trips, v_t_rev, v_p_trips, v_p_km, v_p_rev;
END;
$$;

REVOKE ALL ON FUNCTION public.get_driver_overview(DATE, DATE) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_driver_overview(DATE, DATE) TO authenticated;
