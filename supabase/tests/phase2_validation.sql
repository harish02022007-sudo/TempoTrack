-- =============================================================================
-- TempoTrack — Phase 2 Comprehensive Audit & Validation Suite
-- Run inside Supabase SQL Editor AFTER migrations 00001..00004.
-- Runs inside BEGIN ... ROLLBACK so zero test data persists.
-- =============================================================================

BEGIN;

DO $$
DECLARE
  v_biz_a      UUID := gen_random_uuid();
  v_biz_b      UUID := gen_random_uuid();
  v_comp_a1    UUID := gen_random_uuid();
  v_comp_a2    UUID := gen_random_uuid();
  v_comp_b1    UUID := gen_random_uuid();
  v_trip1      UUID := gen_random_uuid();
  v_trip2      UUID := gen_random_uuid();
  v_trip_canc  UUID := gen_random_uuid();
  v_dec        RECORD;
  v_jan        RECORD;
  v_failed     BOOLEAN;
  v_audit_ct   INTEGER;
BEGIN
  -- Setup two isolated businesses to test cross-tenant integrity
  INSERT INTO public.businesses (id, name) VALUES (v_biz_a, 'Audit Biz A');
  INSERT INTO public.businesses (id, name) VALUES (v_biz_b, 'Audit Biz B');

  INSERT INTO public.companies (id, business_id, name) VALUES (v_comp_a1, v_biz_a, 'Alpha Metals');
  INSERT INTO public.companies (id, business_id, name) VALUES (v_comp_a2, v_biz_a, 'Beta Tools');
  INSERT INTO public.companies (id, business_id, name) VALUES (v_comp_b1, v_biz_b, 'Other Biz Co');

  -- 1. Cross-business FK rejection on trips
  v_failed := FALSE;
  BEGIN
    INSERT INTO public.trips (business_id, trip_code, trip_date, pickup_company_id, destination_company_id, distance_km, base_charge)
    VALUES (v_biz_a, 'X-BIZ-01', '2026-12-10', v_comp_b1, v_comp_a2, 10, 500);
  EXCEPTION WHEN raise_exception THEN
    v_failed := TRUE;
  END;
  ASSERT v_failed, 'Cross-business pickup_company_id must be rejected';

  -- 2. Multiple trips on the same day + auto total_revenue
  INSERT INTO public.trips (id, business_id, trip_code, trip_date, pickup_company_id, destination_company_id, distance_km, base_charge, additional_charge, status)
  VALUES (v_trip1, v_biz_a, 'AUD-001', '2026-12-10', v_comp_a1, v_comp_a2, 20, 1500, 500, 'Completed');

  INSERT INTO public.trips (id, business_id, trip_code, trip_date, pickup_company_id, destination_company_id, distance_km, base_charge, additional_charge, status)
  VALUES (v_trip2, v_biz_a, 'AUD-002', '2026-12-10', v_comp_a2, v_comp_a1, 30, 3000, 0, 'Completed');

  INSERT INTO public.trips (id, business_id, trip_code, trip_date, pickup_company_id, destination_company_id, distance_km, base_charge, status)
  VALUES (v_trip_canc, v_biz_a, 'AUD-CANC', '2026-12-10', v_comp_a1, v_comp_a2, 5, 800, 'Cancelled');

  ASSERT (SELECT total_revenue FROM public.trips WHERE id = v_trip1) = 2000.00, 'Trip 1 total_revenue must equal 2000';

  -- 3. Duplicate trip_code prevention (case-insensitive)
  v_failed := FALSE;
  BEGIN
    INSERT INTO public.trips (business_id, trip_code, trip_date, pickup_company_id, destination_company_id, distance_km, base_charge)
    VALUES (v_biz_a, 'aud-001', '2026-12-11', v_comp_a1, v_comp_a2, 10, 500);
  EXCEPTION WHEN unique_violation THEN
    v_failed := TRUE;
  END;
  ASSERT v_failed, 'Duplicate trip_code must be rejected';

  -- 4. Multiple goods items + cross-business trip_item rejection
  INSERT INTO public.trip_items (trip_id, business_id, item_name, quantity, unit) VALUES
    (v_trip1, v_biz_a, 'Metal rods', 500, 'kg'),
    (v_trip1, v_biz_a, 'Machine patterns', 2, 'units');
  ASSERT (SELECT COUNT(*) FROM public.trip_items WHERE trip_id = v_trip1) = 2, 'Must allow multiple goods items';

  v_failed := FALSE;
  BEGIN
    INSERT INTO public.trip_items (trip_id, business_id, item_name, quantity, unit)
    VALUES (v_trip1, v_biz_b, 'Intruder item', 1, 'unit');
  EXCEPTION WHEN raise_exception THEN
    v_failed := TRUE;
  END;
  ASSERT v_failed, 'Cross-business trip_item must be rejected';

  -- 5. Partial payments across Dec & Jan + Cancelled trip payment rejection
  INSERT INTO public.payments (business_id, trip_id, company_id, payment_date, amount, payment_method) VALUES
    (v_biz_a, v_trip1, v_comp_a1, '2026-12-12', 1000, 'Cash'),
    (v_biz_a, v_trip1, v_comp_a1, '2027-01-05', 1000, 'UPI'),
    (v_biz_a, v_trip2, v_comp_a2, '2026-12-12', 3000, 'Bank Transfer');

  v_failed := FALSE;
  BEGIN
    INSERT INTO public.payments (business_id, trip_id, company_id, payment_date, amount, payment_method)
    VALUES (v_biz_a, v_trip_canc, v_comp_a1, '2026-12-12', 100, 'Cash');
  EXCEPTION WHEN raise_exception THEN
    v_failed := TRUE;
  END;
  ASSERT v_failed, 'Payment on Cancelled trip must be rejected';

  -- 6. Overpayment prevention
  v_failed := FALSE;
  BEGIN
    INSERT INTO public.payments (business_id, trip_id, company_id, payment_date, amount, payment_method)
    VALUES (v_biz_a, v_trip1, v_comp_a1, '2027-01-10', 50, 'Cash');
  EXCEPTION WHEN raise_exception THEN
    v_failed := TRUE;
  END;
  ASSERT v_failed, 'Overpayment beyond trip total_revenue must be rejected';

  -- 7. Lowering trip revenue below existing payments must be rejected (NEW audit fix)
  v_failed := FALSE;
  BEGIN
    UPDATE public.trips SET base_charge = 500, additional_charge = 0 WHERE id = v_trip1;
  EXCEPTION WHEN raise_exception THEN
    v_failed := TRUE;
  END;
  ASSERT v_failed, 'Reducing trip revenue below already paid amount must be rejected';

  -- 8. Cross-business payment company rejection (NEW audit fix)
  v_failed := FALSE;
  BEGIN
    INSERT INTO public.payments (business_id, trip_id, company_id, payment_date, amount, payment_method)
    VALUES (v_biz_a, v_trip1, v_comp_b1, '2026-12-15', 1, 'Cash');
  EXCEPTION WHEN raise_exception THEN
    v_failed := TRUE;
  END;
  ASSERT v_failed, 'Cross-business payment company must be rejected';

  -- 9. Negative amount / distance CHECK constraint tests
  v_failed := FALSE;
  BEGIN
    INSERT INTO public.trips (business_id, trip_code, trip_date, pickup_company_id, destination_company_id, distance_km, base_charge)
    VALUES (v_biz_a, 'NEG-001', '2026-12-12', v_comp_a1, v_comp_a2, -5, 100);
  EXCEPTION WHEN check_violation THEN
    v_failed := TRUE;
  END;
  ASSERT v_failed, 'Negative distance_km must be rejected';

  -- 10. Fuel auto-calculation + expenses
  INSERT INTO public.fuel_records (business_id, purchase_date, fuel_station, litres, price_per_litre)
  VALUES (v_biz_a, '2026-12-15', 'Audit Pump', 15, 100);
  ASSERT (SELECT total_amount FROM public.fuel_records WHERE business_id = v_biz_a) = 1500.00, 'Fuel total must equal litres * price';

  INSERT INTO public.expenses (business_id, expense_date, category, description, amount) VALUES
    (v_biz_a, '2026-12-16', 'Repairs', 'Audit repair', 500),
    (v_biz_a, '2026-12-18', 'Washing', 'Audit wash', 200);

  -- 11. Financial reconciliation (Dec 2026 vs Jan 2027)
  SELECT * INTO v_dec FROM public.get_financial_summary(v_biz_a, '2026-12-01', '2026-12-31');
  ASSERT v_dec.total_completed_trips = 2, 'Dec completed trips must exclude Cancelled trip';
  ASSERT v_dec.revenue_earned = 5000.00, 'Dec revenue must be 5000';
  ASSERT v_dec.cash_collected = 4000.00, 'Dec cash collected must be 4000';
  ASSERT v_dec.outstanding_balance = 1000.00, 'Dec outstanding must be 1000';
  ASSERT v_dec.diesel_purchases = 1500.00, 'Dec diesel purchases must be 1500';
  ASSERT v_dec.maintenance_expenses = 500.00, 'Dec maintenance must be 500';
  ASSERT v_dec.other_expenses = 200.00, 'Dec other expenses must be 200';
  ASSERT v_dec.total_expenses = 2200.00, 'Dec total expenses must be 2200';
  ASSERT v_dec.operating_profit = 2800.00, 'Dec operating profit must be 2800';

  SELECT * INTO v_jan FROM public.get_financial_summary(v_biz_a, '2027-01-01', '2027-01-31');
  ASSERT v_jan.revenue_earned = 0.00, 'Jan revenue from Dec trips must be 0';
  ASSERT v_jan.cash_collected = 1000.00, 'Jan cash collected must be 1000';
  ASSERT v_jan.outstanding_balance = 0.00, 'Jan outstanding must be 0';

  -- 12. Soft delete & Audit log verification
  UPDATE public.expenses SET deleted_at = NOW() WHERE business_id = v_biz_a AND description = 'Audit wash';
  SELECT COUNT(*) INTO v_audit_ct FROM public.audit_logs WHERE business_id = v_biz_a AND action = 'SOFT_DELETE';
  ASSERT v_audit_ct >= 1, 'Soft delete must write SOFT_DELETE audit log';

  -- 13. company_balances view sanity check
  ASSERT (SELECT pending_balance FROM public.company_balances WHERE company_id = v_comp_a1) = 0.00, 'Alpha Metals should have 0 final balance';

  RAISE NOTICE 'ALL 13 PHASE 2 AUDIT & VALIDATION TESTS PASSED!';
END;
$$;

ROLLBACK;
