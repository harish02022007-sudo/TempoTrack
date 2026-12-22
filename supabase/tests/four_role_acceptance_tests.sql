-- =============================================================================
-- TempoTrack — Four-Role & Independent Owner Acceptance Test Suite
-- Run inside Supabase SQL Editor AFTER migration 00006.
-- Runs inside BEGIN ... ROLLBACK so zero test records remain.
-- =============================================================================

BEGIN;

DO $$
DECLARE
  v_admin    UUID := gen_random_uuid();
  v_mgr_a    UUID := gen_random_uuid();
  v_ind_a    UUID := gen_random_uuid();
  v_ind_b    UUID := gen_random_uuid();
  v_drv_a    UUID := gen_random_uuid();
  v_co_a     UUID := gen_random_uuid();
  v_biz_ia   UUID;
  v_biz_ib   UUID;
  v_veh_a1   UUID := gen_random_uuid();
  v_veh_ia1  UUID := gen_random_uuid();
  v_veh_ia2  UUID := gen_random_uuid();
  v_failed   BOOLEAN;
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    (v_admin, 'admin4@test.in'),
    (v_mgr_a, 'mgra4@test.in'),
    (v_ind_a, 'inda4@test.in'),
    (v_ind_b, 'indb4@test.in'),
    (v_drv_a, 'drva4@test.in');

  INSERT INTO public.businesses (id, name, business_type)
  VALUES (v_co_a, 'Company A Fleet', 'company');

  UPDATE public.profiles SET platform_role = 'main_admin' WHERE id = v_admin;
  PERFORM public.assign_user_role_and_business(v_mgr_a, 'business_manager', v_co_a);
  PERFORM public.assign_user_role_and_business(v_drv_a, 'driver', v_co_a);

  -- Company A vehicle assigned to Driver A
  INSERT INTO public.vehicles (id, business_id, registration_no, vehicle_name)
  VALUES (v_veh_a1, v_co_a, 'TN-01-CA-1111', 'Company A Tempo');
  PERFORM public.assign_driver_to_vehicle(v_co_a, v_veh_a1, v_drv_a, 'Driver A assigned');

  -- Independent Owner A creates private workspace + first vehicle
  PERFORM set_config('request.jwt.claim.sub', v_ind_a::TEXT, TRUE);
  v_biz_ia := public.create_independent_owner_workspace('Murugan Mini-Tempo', 'Ambattur', 'TN-10-IA-0001', 'Tata Ace');
  ASSERT (SELECT business_type FROM public.businesses WHERE id = v_biz_ia) = 'independent', 'Workspace must be independent';
  ASSERT (SELECT platform_role FROM public.profiles WHERE id = v_ind_a) = 'independent_owner', 'Role must be independent_owner';

  -- Independent Owner A registers MULTIPLE vehicles (v_veh_ia1 & v_veh_ia2)
  INSERT INTO public.vehicles (id, business_id, registration_no, vehicle_name) VALUES
    (v_veh_ia1, v_biz_ia, 'TN-10-IA-0002', 'Bolero Pickup'),
    (v_veh_ia2, v_biz_ia, 'TN-10-IA-0003', 'Dost Lite');

  -- Independent Owner A CANNOT self-escalate to main_admin
  v_failed := FALSE;
  BEGIN
    UPDATE public.profiles SET platform_role = 'main_admin' WHERE id = v_ind_a;
  EXCEPTION WHEN raise_exception THEN
    v_failed := TRUE;
  END;
  ASSERT v_failed, 'Independent Owner must NOT escalate to main_admin';

  -- Independent Owner B creates separate private workspace
  PERFORM set_config('request.jwt.claim.sub', v_ind_b::TEXT, TRUE);
  v_biz_ib := public.create_independent_owner_workspace('Kumar Transport', 'Guindy', 'TN-09-IB-0001', 'Ashok Leyland Dost');

  -- Verify strict isolation between Ind Owner A, Ind Owner B, and Company A
  ASSERT public.is_manager_of_business(v_biz_ib) = TRUE, 'Ind Owner B accesses own workspace';
  ASSERT public.is_manager_of_business(v_biz_ia) = FALSE, 'Ind Owner B blocked from Ind Owner A workspace';
  ASSERT public.is_manager_of_business(v_co_a) = FALSE, 'Ind Owner B blocked from Company A';

  -- Verify deactivation blocks access immediately
  PERFORM set_config('request.jwt.claim.sub', v_admin::TEXT, TRUE);
  UPDATE public.profiles SET is_active = FALSE WHERE id = v_ind_b;

  PERFORM set_config('request.jwt.claim.sub', v_ind_b::TEXT, TRUE);
  ASSERT public.is_manager_of_business(v_biz_ib) = FALSE, 'Deactivated user must lose workspace access immediately';

  -- Verify Main Admin accesses ALL businesses (company + independent)
  PERFORM set_config('request.jwt.claim.sub', v_admin::TEXT, TRUE);
  ASSERT public.is_manager_of_business(v_co_a) = TRUE, 'Main Admin accesses Company A';
  ASSERT public.is_manager_of_business(v_biz_ia) = TRUE, 'Main Admin accesses Ind Owner A';
  ASSERT public.is_manager_of_business(v_biz_ib) = TRUE, 'Main Admin accesses Ind Owner B';

  RAISE NOTICE 'ALL FOUR-ROLE & INDEPENDENT OWNER ACCEPTANCE TESTS PASSED!';
END;
$$;

ROLLBACK;
