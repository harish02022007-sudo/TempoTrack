-- =============================================================================
-- TempoTrack V1 — Migration 00012: Driver Personal Workspace Bootstrap &
-- Nullable payments.company_id for Flexible/One-Time Customer Trips
-- Forward-only, Safe & Idempotent
-- =============================================================================

-- 1. Allow payments on residential / one-time customer trips that have no
--    legacy public.companies row (linked via trip_id instead).
ALTER TABLE public.payments
  ALTER COLUMN company_id DROP NOT NULL;

-- 2. Idempotent RPC so any authenticated Driver (never Main Admin) always has
--    their own isolated business_id workspace in PostgreSQL for RLS ownership.
CREATE OR REPLACE FUNCTION public.ensure_driver_workspace()
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_user_id     UUID := auth.uid();
  v_business_id UUID;
  v_full_name   TEXT;
BEGIN
  IF v_user_id IS NULL THEN
    RAISE EXCEPTION 'Unauthorized: Sign in required.';
  END IF;

  IF public.is_main_admin() THEN
    RAISE EXCEPTION 'Forbidden: Main Admin does not own a driver transport workspace.';
  END IF;

  SELECT bm.business_id
    INTO v_business_id
    FROM public.business_members bm
   WHERE bm.user_id = v_user_id
     AND bm.is_active = TRUE
   ORDER BY bm.created_at ASC
   LIMIT 1;

  IF v_business_id IS NOT NULL THEN
    RETURN v_business_id;
  END IF;

  SELECT NULLIF(trim(full_name), '')
    INTO v_full_name
    FROM public.profiles
   WHERE id = v_user_id;

  INSERT INTO public.businesses (name, currency, location)
  VALUES (
    COALESCE(v_full_name, 'Driver') || ' Transport',
    'INR',
    'Tamil Nadu, India'
  )
  RETURNING id INTO v_business_id;

  INSERT INTO public.business_members (business_id, user_id, role, is_active)
  VALUES (v_business_id, v_user_id, 'owner', TRUE)
  ON CONFLICT (business_id, user_id) DO NOTHING;

  RETURN v_business_id;
END;
$$;

REVOKE ALL ON FUNCTION public.ensure_driver_workspace() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.ensure_driver_workspace() TO authenticated;

-- 3. Notify PostgREST to pick up the new RPC & nullable column immediately.
NOTIFY pgrst, 'reload schema';
