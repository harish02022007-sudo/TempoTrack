-- =============================================================================
-- TempoTrack — Migration 00002: Trusted Financial Triggers, Views, RPCs & Audit
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Auto-calculate trips.total_revenue = base_charge + additional_charge
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.calculate_trip_total_revenue()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.total_revenue := ROUND(COALESCE(NEW.base_charge, 0) + COALESCE(NEW.additional_charge, 0), 2);
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_trips_calc_revenue
  BEFORE INSERT OR UPDATE OF base_charge, additional_charge
  ON public.trips
  FOR EACH ROW EXECUTE FUNCTION public.calculate_trip_total_revenue();

-- -----------------------------------------------------------------------------
-- 2. Auto-calculate fuel_records.total_amount = ROUND(litres * price_per_litre, 2)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.calculate_fuel_total()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  NEW.total_amount := ROUND(COALESCE(NEW.litres, 0) * COALESCE(NEW.price_per_litre, 0), 2);
  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_fuel_calc_total
  BEFORE INSERT OR UPDATE OF litres, price_per_litre
  ON public.fuel_records
  FOR EACH ROW EXECUTE FUNCTION public.calculate_fuel_total();

-- -----------------------------------------------------------------------------
-- 3. Prevent overpayment on trips (validates inside transaction on DB side)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.validate_payment_against_trip()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  v_trip_revenue   NUMERIC(12, 2);
  v_trip_business  UUID;
  v_trip_status    TEXT;
  v_trip_deleted   TIMESTAMPTZ;
  v_existing_paid  NUMERIC(12, 2);
BEGIN
  -- Skip validation when soft-deleting a payment
  IF NEW.deleted_at IS NOT NULL THEN
    RETURN NEW;
  END IF;

  SELECT total_revenue, business_id, status, deleted_at
    INTO v_trip_revenue, v_trip_business, v_trip_status, v_trip_deleted
    FROM public.trips
   WHERE id = NEW.trip_id
   FOR UPDATE;

  IF NOT FOUND OR v_trip_deleted IS NOT NULL THEN
    RAISE EXCEPTION 'Cannot record payment: trip % does not exist or is deleted.', NEW.trip_id;
  END IF;

  IF v_trip_business <> NEW.business_id THEN
    RAISE EXCEPTION 'Cannot record payment: trip belongs to a different business.';
  END IF;

  IF v_trip_status = 'Cancelled' THEN
    RAISE EXCEPTION 'Cannot record payment against a Cancelled trip.';
  END IF;

  SELECT COALESCE(SUM(amount), 0)
    INTO v_existing_paid
    FROM public.payments
   WHERE trip_id = NEW.trip_id
     AND deleted_at IS NULL
     AND id <> COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::UUID);

  IF (v_existing_paid + NEW.amount) > v_trip_revenue THEN
    RAISE EXCEPTION 'Payment exceeds outstanding balance. Trip total: ₹%, Already paid: ₹%, Attempted: ₹%, Remaining balance: ₹%.',
      v_trip_revenue, v_existing_paid, NEW.amount, (v_trip_revenue - v_existing_paid);
  END IF;

  RETURN NEW;
END;
$$;

CREATE TRIGGER trg_payments_validate_balance
  BEFORE INSERT OR UPDATE OF amount, trip_id, deleted_at
  ON public.payments
  FOR EACH ROW EXECUTE FUNCTION public.validate_payment_against_trip();

-- -----------------------------------------------------------------------------
-- 4. Generic immutable audit log trigger
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.write_audit_log()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_action TEXT;
BEGIN
  IF TG_OP = 'INSERT' THEN
    v_action := 'INSERT';
    INSERT INTO public.audit_logs (business_id, entity_type, entity_id, action, old_data, new_data, actor_id)
    VALUES (NEW.business_id, TG_TABLE_NAME, NEW.id, v_action, NULL, to_jsonb(NEW), auth.uid());
    RETURN NEW;
  ELSIF TG_OP = 'UPDATE' THEN
    IF OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL THEN
      v_action := 'SOFT_DELETE';
    ELSE
      v_action := 'UPDATE';
    END IF;
    INSERT INTO public.audit_logs (business_id, entity_type, entity_id, action, old_data, new_data, actor_id)
    VALUES (NEW.business_id, TG_TABLE_NAME, NEW.id, v_action, to_jsonb(OLD), to_jsonb(NEW), auth.uid());
    RETURN NEW;
  END IF;
  RETURN NULL;
END;
$$;

CREATE TRIGGER trg_audit_companies
  AFTER INSERT OR UPDATE ON public.companies
  FOR EACH ROW EXECUTE FUNCTION public.write_audit_log();

CREATE TRIGGER trg_audit_trips
  AFTER INSERT OR UPDATE ON public.trips
  FOR EACH ROW EXECUTE FUNCTION public.write_audit_log();

CREATE TRIGGER trg_audit_payments
  AFTER INSERT OR UPDATE ON public.payments
  FOR EACH ROW EXECUTE FUNCTION public.write_audit_log();

CREATE TRIGGER trg_audit_fuel_records
  AFTER INSERT OR UPDATE ON public.fuel_records
  FOR EACH ROW EXECUTE FUNCTION public.write_audit_log();

CREATE TRIGGER trg_audit_expenses
  AFTER INSERT OR UPDATE ON public.expenses
  FOR EACH ROW EXECUTE FUNCTION public.write_audit_log();

-- -----------------------------------------------------------------------------
-- 5. View: trip_payment_summaries (always respects RLS of underlying tables)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.trip_payment_summaries
WITH (security_invoker = true)
AS
SELECT
  t.id AS trip_id,
  t.business_id,
  t.trip_code,
  t.trip_date,
  t.pickup_company_id,
  t.destination_company_id,
  t.distance_km,
  t.total_revenue,
  COALESCE(SUM(p.amount) FILTER (WHERE p.deleted_at IS NULL), 0)::NUMERIC(12, 2) AS paid_amount,
  (t.total_revenue - COALESCE(SUM(p.amount) FILTER (WHERE p.deleted_at IS NULL), 0))::NUMERIC(12, 2) AS outstanding_balance,
  t.status
FROM public.trips t
LEFT JOIN public.payments p ON p.trip_id = t.id AND p.deleted_at IS NULL
WHERE t.deleted_at IS NULL
GROUP BY t.id;

-- -----------------------------------------------------------------------------
-- 6. RPC: get_financial_summary
--    Strictly separates Revenue Earned (trip_date) from Cash Collected (payment_date)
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
  IF p_end_date < p_start_date THEN
    RAISE EXCEPTION 'End date (%) must be on or after start date (%).', p_end_date, p_start_date;
  END IF;

  -- Revenue earned: Completed billable trips dated within [p_start_date, p_end_date]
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

  -- Cash collected: Valid payments received within [p_start_date, p_end_date]
  SELECT COALESCE(SUM(p.amount), 0)
  INTO v_cash
  FROM public.payments p
  WHERE p.business_id = p_business_id
    AND p.deleted_at IS NULL
    AND p.payment_date BETWEEN p_start_date AND p_end_date;

  -- Outstanding as of p_end_date for completed trips up to p_end_date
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

  -- Diesel purchases (NOT assumed consumption)
  SELECT COALESCE(SUM(f.total_amount), 0)
  INTO v_diesel
  FROM public.fuel_records f
  WHERE f.business_id = p_business_id
    AND f.deleted_at IS NULL
    AND f.purchase_date BETWEEN p_start_date AND p_end_date;

  -- Maintenance vs other expenses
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
