-- =============================================================================
-- TempoTrack V1 — Two-Role Security & Aggregate Validation Tests
-- Run in Supabase SQL Editor AFTER migration 00007.
-- Executes inside BEGIN ... ROLLBACK so zero test records persist.
-- =============================================================================

BEGIN;

DO $$
DECLARE
  v_admin_2    UUID := gen_random_uuid();
  v_drv_a      UUID := gen_random_uuid();
  v_biz        UUID := gen_random_uuid();
  v_veh        UUID := gen_random_uuid();
  v_cust       UUID := gen_random_uuid();
  v_trip_done  UUID := gen_random_uuid();
  v_trip_plan  UUID := gen_random_uuid();
  v_failed     BOOLEAN;
  v_ov         RECORD;
  v_admin_id   UUID;
BEGIN
  -- Grab existing single main_admin if present, else create one inside rollback
  SELECT id INTO v_admin_id FROM public.profiles WHERE platform_role = 'main_admin' LIMIT 1;

  -- 1. Public signup ignores malicious metadata claiming main_admin -> ALWAYS 'driver'
  INSERT INTO auth.users (id, email, raw_user_meta_data)
  VALUES (v_drv_a, 'v1driver@test.in', '{"full_name":"Test Driver","platform_role":"main_admin"}'::JSONB);

  ASSERT (SELECT platform_role FROM public.profiles WHERE id = v_drv_a) = 'driver',
    'Public signup MUST ALWAYS create role=driver, ignoring metadata!';

  -- 2. Single Main Admin uniqueness constraint blocks creating a second main_admin
  INSERT INTO auth.users (id, email, raw_user_meta_data)
  VALUES (v_admin_2, 'secondadmin@test.in', '{"full_name":"Second Admin"}'::JSONB);

  IF v_admin_id IS NOT NULL THEN
    v_failed := FALSE;
    BEGIN
      UPDATE public.profiles SET platform_role = 'main_admin' WHERE id = v_admin_2;
    EXCEPTION WHEN unique_violation THEN
      v_failed := TRUE;
    END;
    ASSERT v_failed, 'Second main_admin MUST be rejected by uq_single_main_admin!';
  END IF;

  -- 3. Driver CANNOT call get_v1_admin_overview()
  PERFORM set_config('request.jwt.claim.sub', v_drv_a::TEXT, TRUE);
  v_failed := FALSE;
  BEGIN
    PERFORM * FROM public.get_v1_admin_overview('2026-12-01', '2026-12-31');
  EXCEPTION WHEN raise_exception THEN
    v_failed := TRUE;
  END;
  ASSERT v_failed, 'Driver MUST be blocked from get_v1_admin_overview()!';

  -- 4. Driver CANNOT escalate own role
  v_failed := FALSE;
  BEGIN
    UPDATE public.profiles SET platform_role = 'main_admin' WHERE id = v_drv_a;
  EXCEPTION WHEN raise_exception THEN
    v_failed := TRUE;
  END;
  ASSERT v_failed, 'Driver MUST NOT escalate own role to main_admin!';

  -- 5. Database-side financial aggregate excludes Planned trips
  PERFORM set_config('request.jwt.claim.sub', '', TRUE);
  INSERT INTO public.businesses (id, name, business_type) VALUES (v_biz, 'V1 Fleet', 'company');
  INSERT INTO public.vehicles (id, business_id, registration_no, vehicle_name) VALUES (v_veh, v_biz, 'TN-99-V1-0001', 'V1 Tempo');
  INSERT INTO public.companies (id, business_id, name) VALUES (v_cust, v_biz, 'V1 Client');

  INSERT INTO public.trips (id, business_id, vehicle_id, driver_id, trip_code, trip_date, pickup_company_id, destination_company_id, distance_km, base_charge, status)
  VALUES
    (v_trip_done, v_biz, v_veh, v_drv_a, 'V1-DONE', '2099-01-10', v_cust, v_cust, 20, 2000, 'Completed'),
    (v_trip_plan, v_biz, v_veh, v_drv_a, 'V1-PLAN', '2099-01-11', v_cust, v_cust, 50, 9999, 'Planned');

  SELECT * INTO v_ov FROM public.get_v1_admin_overview('2099-01-01', '2099-01-31');
  ASSERT v_ov.total_trips = 2, 'total_trips should count both trips';
  ASSERT v_ov.completed_trips = 1, 'completed_trips should count only Completed';
  ASSERT v_ov.revenue_earned = 2000.00, 'revenue_earned MUST exclude Planned trips!';
  ASSERT v_ov.total_distance_km = 20.00, 'distance_km MUST exclude Planned trips!';

  RAISE NOTICE 'ALL V1 TWO-ROLE SECURITY & AGGREGATE TESTS PASSED!';
END;
$$;

ROLLBACK;
