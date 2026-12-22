-- =============================================================================
-- TempoTrack — Migration 00006: Four-Role RBAC & Independent Owner Workspaces
-- Adds:
--   1. `independent_owner` role alongside main_admin, business_manager, driver
--   2. `businesses.business_type` ('company' | 'independent') + owner_user_id
--   3. `vehicles.vehicle_type` and `vehicles.make_model`
--   4. `invitations` table for secure company/driver onboarding (no self-joining!)
--   5. Atomic RPC `create_independent_owner_workspace(...)`
--   6. Updated RBAC helper functions & RLS policies enforcing strict isolation
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Upgrade businesses with business_type & owner_user_id
-- -----------------------------------------------------------------------------
ALTER TABLE public.businesses
  ADD COLUMN IF NOT EXISTS business_type TEXT NOT NULL DEFAULT 'company'
    CHECK (business_type IN ('company', 'independent')),
  ADD COLUMN IF NOT EXISTS owner_user_id UUID REFERENCES public.profiles(id);

CREATE INDEX IF NOT EXISTS idx_businesses_type ON public.businesses(business_type);
CREATE INDEX IF NOT EXISTS idx_businesses_owner ON public.businesses(owner_user_id);

-- -----------------------------------------------------------------------------
-- 2. Upgrade vehicles with optional vehicle_type & make_model
-- -----------------------------------------------------------------------------
ALTER TABLE public.vehicles
  ADD COLUMN IF NOT EXISTS vehicle_type TEXT DEFAULT 'Mini-Tempo',
  ADD COLUMN IF NOT EXISTS make_model TEXT;

-- -----------------------------------------------------------------------------
-- 3. Expand allowed roles to include 'independent_owner'
-- -----------------------------------------------------------------------------
ALTER TABLE public.profiles
  DROP CONSTRAINT IF EXISTS profiles_platform_role_check;

ALTER TABLE public.profiles
  ADD CONSTRAINT profiles_platform_role_check
  CHECK (platform_role IN ('main_admin', 'business_manager', 'independent_owner', 'driver'));

ALTER TABLE public.business_members
  DROP CONSTRAINT IF EXISTS business_members_role_check;

ALTER TABLE public.business_members
  ADD CONSTRAINT business_members_role_check
  CHECK (role IN ('main_admin', 'business_manager', 'independent_owner', 'owner', 'admin', 'driver'));

-- -----------------------------------------------------------------------------
-- 4. Invitations table (authorized onboarding — never self-join by typing name!)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.invitations (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id   UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  email         TEXT NOT NULL,
  role          TEXT NOT NULL CHECK (role IN ('business_manager', 'driver')),
  vehicle_id    UUID REFERENCES public.vehicles(id) ON DELETE SET NULL,
  status        TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'revoked', 'expired')),
  invited_by    UUID REFERENCES auth.users(id),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  expires_at    TIMESTAMPTZ NOT NULL DEFAULT (NOW() + INTERVAL '7 days')
);

CREATE INDEX IF NOT EXISTS idx_invitations_email ON public.invitations(lower(email)) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS idx_invitations_business ON public.invitations(business_id);

ALTER TABLE public.invitations ENABLE ROW LEVEL SECURITY;

-- -----------------------------------------------------------------------------
-- 5. Update RBAC helper functions (respects is_active = TRUE on deactivation!)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_active_user()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.profiles p
    WHERE p.id = auth.uid()
      AND p.is_active = TRUE
  );
$$;

CREATE OR REPLACE FUNCTION public.is_manager_of_business(p_business_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_main_admin() OR (
    public.is_active_user() AND EXISTS (
      SELECT 1
      FROM public.business_members bm
      WHERE bm.business_id = p_business_id
        AND bm.user_id = auth.uid()
        AND bm.is_active = TRUE
        AND bm.role IN ('business_manager', 'independent_owner', 'owner', 'admin', 'main_admin')
    )
  );
$$;

CREATE OR REPLACE FUNCTION public.is_driver_assigned_vehicle(p_vehicle_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT p_vehicle_id IS NOT NULL AND public.is_active_user() AND EXISTS (
    SELECT 1
    FROM public.driver_vehicle_assignments dva
    WHERE dva.vehicle_id = p_vehicle_id
      AND dva.driver_id = auth.uid()
      AND dva.is_active = TRUE
  );
$$;

CREATE OR REPLACE FUNCTION public.is_independent_owner_of(p_business_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT public.is_active_user() AND EXISTS (
    SELECT 1
    FROM public.businesses b
    WHERE b.id = p_business_id
      AND b.business_type = 'independent'
      AND b.owner_user_id = auth.uid()
      AND b.is_active = TRUE
  );
$$;

-- -----------------------------------------------------------------------------
-- 6. Atomic Independent Owner Onboarding RPC (no legal company required!)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_independent_owner_workspace(
  p_display_name TEXT,
  p_location     TEXT DEFAULT 'Tamil Nadu, India',
  p_reg_no       TEXT DEFAULT NULL,
  p_vehicle_name TEXT DEFAULT 'My Mini-Tempo'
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
    RAISE EXCEPTION 'Authentication required.';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'Account is inactive.';
  END IF;

  -- Prevent silently replacing an existing independent workspace
  SELECT id INTO v_business_id
    FROM public.businesses
   WHERE business_type = 'independent'
     AND owner_user_id = v_user_id
   LIMIT 1;

  IF v_business_id IS NOT NULL THEN
    RETURN v_business_id;
  END IF;

  INSERT INTO public.businesses (name, business_type, owner_user_id, currency, location, is_active)
  VALUES (
    COALESCE(NULLIF(trim(p_display_name), ''), 'Independent Owner Workspace'),
    'independent',
    v_user_id,
    'INR',
    COALESCE(NULLIF(trim(p_location), ''), 'Tamil Nadu, India'),
    TRUE
  )
  RETURNING id INTO v_business_id;

  -- Promote ONLY from default driver -> independent_owner (never demote main_admin/manager)
  UPDATE public.profiles
     SET platform_role = 'independent_owner'
   WHERE id = v_user_id
     AND platform_role = 'driver';

  INSERT INTO public.business_members (business_id, user_id, role, is_active)
  VALUES (v_business_id, v_user_id, 'independent_owner', TRUE)
  ON CONFLICT (business_id, user_id)
  DO UPDATE SET role = 'independent_owner', is_active = TRUE;

  -- Optional first vehicle registration inside the same transaction
  IF p_reg_no IS NOT NULL AND char_length(trim(p_reg_no)) >= 3 THEN
    INSERT INTO public.vehicles (business_id, registration_no, vehicle_name, vehicle_type)
    VALUES (
      v_business_id,
      upper(trim(p_reg_no)),
      COALESCE(NULLIF(trim(p_vehicle_name), ''), 'My Mini-Tempo'),
      'Mini-Tempo'
    );
  END IF;

  INSERT INTO public.audit_logs (business_id, entity_type, entity_id, action, new_data, actor_id)
  VALUES (
    v_business_id,
    'businesses',
    v_business_id,
    'INSERT',
    jsonb_build_object('business_type', 'independent', 'owner_user_id', v_user_id),
    v_user_id
  );

  RETURN v_business_id;
END;
$$;

REVOKE ALL ON FUNCTION public.create_independent_owner_workspace(TEXT, TEXT, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_independent_owner_workspace(TEXT, TEXT, TEXT, TEXT) TO authenticated;

-- Update assign_user_role_and_business to allow 'independent_owner'
CREATE OR REPLACE FUNCTION public.assign_user_role_and_business(
  p_user_id     UUID,
  p_role        TEXT,
  p_business_id UUID DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_old_role TEXT;
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_main_admin() THEN
    RAISE EXCEPTION 'Forbidden: Only Main Admin can assign platform roles or businesses.';
  END IF;

  IF p_role NOT IN ('main_admin', 'business_manager', 'independent_owner', 'driver') THEN
    RAISE EXCEPTION 'Invalid platform role: %', p_role;
  END IF;

  SELECT platform_role INTO v_old_role FROM public.profiles WHERE id = p_user_id;

  UPDATE public.profiles
     SET platform_role = p_role
   WHERE id = p_user_id;

  IF p_business_id IS NOT NULL THEN
    INSERT INTO public.business_members (business_id, user_id, role, is_active)
    VALUES (p_business_id, p_user_id, p_role, TRUE)
    ON CONFLICT (business_id, user_id)
    DO UPDATE SET role = p_role, is_active = TRUE;

    INSERT INTO public.audit_logs (business_id, entity_type, entity_id, action, old_data, new_data, actor_id)
    VALUES (
      p_business_id,
      'profiles',
      p_user_id,
      'UPDATE',
      jsonb_build_object('platform_role', v_old_role),
      jsonb_build_object('platform_role', p_role, 'business_id', p_business_id),
      auth.uid()
    );
  END IF;
END;
$$;

-- -----------------------------------------------------------------------------
-- 7. Invitations RLS policies
-- -----------------------------------------------------------------------------
CREATE POLICY "Managers, independent owners, and main admin view invitations"
  ON public.invitations FOR SELECT
  USING (
    public.is_main_admin()
    OR public.is_manager_of_business(business_id)
    OR lower(email) = lower(COALESCE(auth.jwt() ->> 'email', ''))
  );

CREATE POLICY "Managers, independent owners, and main admin manage invitations"
  ON public.invitations FOR ALL
  USING (public.is_main_admin() OR public.is_manager_of_business(business_id))
  WITH CHECK (public.is_main_admin() OR public.is_manager_of_business(business_id));
