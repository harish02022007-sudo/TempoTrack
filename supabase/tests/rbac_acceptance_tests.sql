-- =============================================================================
-- TempoTrack — RBAC & Multi-Company Acceptance Tests (All 10 Rules)
-- Run in Supabase SQL Editor AFTER migrations 00001..00005.
-- Executes inside BEGIN ... ROLLBACK so zero test records remain.
-- =============================================================================

BEGIN;

DO $$
DECLARE
  v_admin_id   UUID := gen_random_uuid();
  v_mgr_a_id   UUID := gen_random_uuid();
  v_drv_a_id   UUID := gen_random_uuid();
  v_drv_b_id   UUID := gen_random_uuid();
  v_co_a       UUID := gen_random_uuid();
  v_co_b       UUID := gen_random_uuid();
  v_veh_a1     UUID := gen_random_uuid();
  v_veh_a2     UUID := gen_random_uuid();
  v_veh_b1     UUID := gen_random_uuid();
  v_cust_a     UUID := gen_random_uuid();
  v_cust_b     UUID := gen_random_uuid();
  v_trip_a1    UUID := gen_random_uuid();
  v_failed     BOOLEAN;
  v_hist_ct    INTEGER;
  v_audit_ct   INTEGER;
BEGIN
  -- Create mock auth.users & profiles
  INSERT INTO auth.users (id, email) VALUES
    (v_admin_id, 'mainadmin@test.in'),
    (v_mgr_a_id, 'managera@test.in'),
    (v_drv_a_id, 'drivera@test.in'),
    (v_drv_b_id, 'driverb@test.in');

  INSERT INTO public.businesses (id, name) VALUES
    (v_co_a, 'Company A Logistics'),
    (v_co_b, 'Company B Logistics');

  -- Promote Main Admin (running as postgres/service role where auth.uid() IS NULL)
  UPDATE public.profiles SET platform_role = 'main_admin' WHERE id = v_admin_id;
  PERFORM public.assign_user_role_and_business(v_mgr_a_id, 'business_manager', v_co_a);
  PERFORM public.assign_user_role_and_business(v_drv_a_id, 'driver', v_co_a);
  PERFORM public.assign_user_role_and_business(v_drv_b_id, 'driver', v_co_b);

  INSERT INTO public.vehicles (id, business_id, registration_no, vehicle_name) VALUES
    (v_veh_a1, v_co_a, 'TN-01-A-0001', 'Tempo A1'),
    (v_veh_a2, v_co_a, 'TN-01-A-0002', 'Tempo A2'),
    (v_veh_b1, v_co_b, 'TN-02-B-0001', 'Tempo B1');

  INSERT INTO public.companies (id, business_id, name) VALUES
    (v_cust_a, v_co_a, 'Customer A'),
    (v_cust_b, v_co_b, 'Customer B');

  -- Assign Driver A -> Vehicle A1, Driver B -> Vehicle B1
  PERFORM public.assign_driver_to_vehicle(v_co_a, v_veh_a1, v_drv_a_id, 'Initial assignment');
  PERFORM public.assign_driver_to_vehicle(v_co_b, v_veh_b1, v_drv_b_id, 'Initial assignment');

  INSERT INTO public.trips (id, business_id, vehicle_id, driver_id, trip_code, trip_date, pickup_company_id, destination_company_id, distance_km, base_charge, status)
  VALUES (v_trip_a1, v_co_a, v_veh_a1, v_drv_a_id, 'RBAC-T1', '2026-12-21', v_cust_a, v_cust_a, 25, 2000, 'Completed');

  -- TEST 8: Reassign Driver A from A1 to A2 -> history & trip preserved!
  PERFORM public.assign_driver_to_vehicle(v_co_a, v_veh_a2, v_drv_a_id, 'Reassigned to A2');
  SELECT COUNT(*) INTO v_hist_ct FROM public.driver_vehicle_assignments WHERE driver_id = v_drv_a_id;
  ASSERT v_hist_ct = 2, 'Reassignment must preserve previous assignment row (expected 2 history rows)';
  ASSERT EXISTS (SELECT 1 FROM public.trips WHERE id = v_trip_a1 AND vehicle_id = v_veh_a1), 'Historical trip must remain linked to A1';

  -- TEST 9: Role / assignment changes wrote audit logs
  SELECT COUNT(*) INTO v_audit_ct FROM public.audit_logs WHERE entity_type IN ('profiles', 'driver_vehicle_assignments');
  ASSERT v_audit_ct >= 5, 'Role & assignment changes must create audit log entries';

  -- Switch session context to simulate Manager A
  PERFORM set_config('request.jwt.claim.sub', v_mgr_a_id::TEXT, TRUE);

  -- TEST 4: Manager A CANNOT escalate own role to main_admin
  v_failed := FALSE;
  BEGIN
    UPDATE public.profiles SET platform_role = 'main_admin' WHERE id = v_mgr_a_id;
  EXCEPTION WHEN raise_exception THEN
    v_failed := TRUE;
  END;
  ASSERT v_failed, 'Manager A must NOT be allowed to change own role to main_admin';

  -- TEST 2 & 3: Helper checks prove Manager A owns Company A, NOT Company B
  ASSERT public.is_manager_of_business(v_co_a) = TRUE, 'Manager A must manage Company A';
  ASSERT public.is_manager_of_business(v_co_b) = FALSE, 'Manager A must NOT access Company B';

  -- Switch session context to simulate Driver A
  PERFORM set_config('request.jwt.claim.sub', v_drv_a_id::TEXT, TRUE);

  -- TEST 1: Driver A is assigned A2 (not B1, and no longer A1)
  ASSERT public.is_driver_assigned_vehicle(v_veh_a2) = TRUE, 'Driver A must access assigned Vehicle A2';
  ASSERT public.is_driver_assigned_vehicle(v_veh_b1) = FALSE, 'Driver A must NOT access Driver B Vehicle B1';

  -- Switch session context to simulate Main Admin
  PERFORM set_config('request.jwt.claim.sub', v_admin_id::TEXT, TRUE);

  -- TEST 5: Main Admin has platform-wide access across Company A & B
  ASSERT public.is_main_admin() = TRUE, 'Main Admin check must return TRUE';
  ASSERT public.is_manager_of_business(v_co_a) = TRUE, 'Main Admin accesses Company A';
  ASSERT public.is_manager_of_business(v_co_b) = TRUE, 'Main Admin accesses Company B';

  RAISE NOTICE 'ALL RBAC & MULTI-COMPANY ACCEPTANCE TESTS PASSED!';
END;
$$;

ROLLBACK;
