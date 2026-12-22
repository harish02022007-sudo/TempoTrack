-- =============================================================================
-- TempoTrack — Migration 00005: Final RBAC & Multi-Company Architecture
-- Roles:
--   * main_admin       — Full platform access across ALL companies
--   * business_manager — Scoped strictly to assigned company/companies
--   * driver           — Scoped strictly to currently assigned vehicle(s)
--
-- Note: `public.businesses` represents registered tenant companies on the
-- platform; `public.companies` represents sender/receiver industrial clients.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Upgrade profiles with platform_role & active status
-- -----------------------------------------------------------------------------
ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS platform_role TEXT NOT NULL DEFAULT 'driver'
    CHECK (platform_role IN ('main_admin', 'business_manager', 'driver')),
  ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;

-- Upgrade businesses with active/inactive lifecycle status
ALTER TABLE public.businesses
  ADD COLUMN IF NOT EXISTS is_active BOOLEAN NOT NULL DEFAULT TRUE;

-- Link trips to driver_id (nullable for historical/unassigned planned trips)
ALTER TABLE public.trips
  ADD COLUMN IF NOT EXISTS driver_id UUID REFERENCES public.profiles(id);

CREATE INDEX IF NOT EXISTS idx_trips_driver ON public.trips(driver_id) WHERE deleted_at IS NULL;
CREATE INDEX IF NOT EXISTS idx_trips_vehicle ON public.trips(vehicle_id) WHERE deleted_at IS NULL;

-- Expand business_members allowed roles to include business_manager & main_admin
ALTER TABLE public.business_members
  DROP CONSTRAINT IF EXISTS business_members_role_check;

ALTER TABLE public.business_members
  ADD CONSTRAINT business_members_role_check
  CHECK (role IN ('main_admin', 'business_manager', 'owner', 'admin', 'driver'));

-- -----------------------------------------------------------------------------
-- 2. Driver-to-Vehicle Assignment History (preserves all past assignments)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.driver_vehicle_assignments (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id     UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  vehicle_id      UUID NOT NULL REFERENCES public.vehicles(id) ON DELETE CASCADE,
  driver_id       UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  is_active       BOOLEAN NOT NULL DEFAULT TRUE,
  assigned_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  unassigned_at   TIMESTAMPTZ,
  assigned_by     UUID REFERENCES auth.users(id),
  notes           TEXT,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_dva_active_driver
  ON public.driver_vehicle_assignments(driver_id, vehicle_id)
  WHERE is_active = TRUE;
CREATE INDEX IF NOT EXISTS idx_dva_business
  ON public.driver_vehicle_assignments(business_id);

-- Enforce vehicle belongs to same business
CREATE OR REPLACE FUNCTION public.enforce_same_business_assignment()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.vehicles
     WHERE id = NEW.vehicle_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Vehicle does not belong to the specified company.';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_dva_same_business ON public.driver_vehicle_assignments;
CREATE TRIGGER trg_dva_same_business
  BEFORE INSERT OR UPDATE OF business_id, vehicle_id
  ON public.driver_vehicle_assignments
  FOR EACH ROW EXECUTE FUNCTION public.enforce_same_business_assignment();

-- -----------------------------------------------------------------------------
-- 3. Sessions, Activity Logs & Platform Settings
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.user_sessions (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  business_id   UUID REFERENCES public.businesses(id) ON DELETE SET NULL,
  login_at      TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  logout_at     TIMESTAMPTZ,
  user_agent    TEXT,
  ip_hint       TEXT,
  is_active     BOOLEAN NOT NULL DEFAULT TRUE
);

CREATE INDEX IF NOT EXISTS idx_user_sessions_user ON public.user_sessions(user_id, login_at DESC);

CREATE TABLE IF NOT EXISTS public.user_activity_logs (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  business_id   UUID REFERENCES public.businesses(id) ON DELETE SET NULL,
  event_type    TEXT NOT NULL,
  description   TEXT NOT NULL,
  metadata      JSONB,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_activity_user_time ON public.user_activity_logs(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_activity_biz_time ON public.user_activity_logs(business_id, created_at DESC);

CREATE TABLE IF NOT EXISTS public.platform_settings (
  key         TEXT PRIMARY KEY,
  value       JSONB NOT NULL DEFAULT '{}'::JSONB,
  updated_by  UUID REFERENCES auth.users(id),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- -----------------------------------------------------------------------------
-- 4. Security-Definer RBAC Helper Functions
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_main_admin()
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
      AND p.platform_role = 'main_admin'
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
  SELECT public.is_main_admin() OR EXISTS (
    SELECT 1
    FROM public.business_members bm
    WHERE bm.business_id = p_business_id
      AND bm.user_id = auth.uid()
      AND bm.is_active = TRUE
      AND bm.role IN ('business_manager', 'owner', 'admin', 'main_admin')
  );
$$;

CREATE OR REPLACE FUNCTION public.is_driver_assigned_vehicle(p_vehicle_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT p_vehicle_id IS NOT NULL AND EXISTS (
    SELECT 1
    FROM public.driver_vehicle_assignments dva
    WHERE dva.vehicle_id = p_vehicle_id
      AND dva.driver_id = auth.uid()
      AND dva.is_active = TRUE
  );
$$;

-- -----------------------------------------------------------------------------
-- 5. Anti-Self-Privilege-Escalation Trigger on profiles
--    Prevents drivers or business_managers from changing their own role/status!
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.prevent_profile_role_escalation()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF (NEW.platform_role IS DISTINCT FROM OLD.platform_role
      OR NEW.is_active IS DISTINCT FROM OLD.is_active) THEN
    IF auth.uid() IS NOT NULL AND NOT public.is_main_admin() THEN
      RAISE EXCEPTION 'Forbidden: Only Main Admin can change user roles or active status.';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_profiles_no_self_escalation ON public.profiles;
CREATE TRIGGER trg_profiles_no_self_escalation
  BEFORE UPDATE OF platform_role, is_active
  ON public.profiles
  FOR EACH ROW EXECUTE FUNCTION public.prevent_profile_role_escalation();

-- -----------------------------------------------------------------------------
-- 6. Safe Audited Admin Operations (Driver reassignment & Role assignment)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.assign_driver_to_vehicle(
  p_business_id UUID,
  p_vehicle_id  UUID,
  p_driver_id   UUID,
  p_notes       TEXT DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_assignment_id UUID;
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_manager_of_business(p_business_id) THEN
    RAISE EXCEPTION 'Forbidden: Only Main Admin or assigned Business Manager can assign drivers.';
  END IF;

  -- Close any prior active assignment for this driver inside this business (preserves history!)
  UPDATE public.driver_vehicle_assignments
     SET is_active = FALSE,
         unassigned_at = NOW()
   WHERE business_id = p_business_id
     AND driver_id = p_driver_id
     AND is_active = TRUE;

  INSERT INTO public.driver_vehicle_assignments (
    business_id, vehicle_id, driver_id, is_active, assigned_at, assigned_by, notes
  ) VALUES (
    p_business_id, p_vehicle_id, p_driver_id, TRUE, NOW(), auth.uid(), p_notes
  )
  RETURNING id INTO v_assignment_id;

  -- Ensure driver has active membership record
  INSERT INTO public.business_members (business_id, user_id, role, is_active)
  VALUES (p_business_id, p_driver_id, 'driver', TRUE)
  ON CONFLICT (business_id, user_id)
  DO UPDATE SET is_active = TRUE;

  INSERT INTO public.audit_logs (business_id, entity_type, entity_id, action, new_data, actor_id)
  VALUES (
    p_business_id,
    'driver_vehicle_assignments',
    v_assignment_id,
    'INSERT',
    jsonb_build_object(
      'vehicle_id', p_vehicle_id,
      'driver_id', p_driver_id,
      'notes', p_notes
    ),
    auth.uid()
  );

  RETURN v_assignment_id;
END;
$$;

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
    RAISE EXCEPTION 'Forbidden: Only Main Admin can assign platform roles or companies.';
  END IF;

  IF p_role NOT IN ('main_admin', 'business_manager', 'driver') THEN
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
-- 7. Enable RLS on new tables & tighten Policies for Strict 3-Role Separation
-- -----------------------------------------------------------------------------
ALTER TABLE public.driver_vehicle_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_sessions              ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_activity_logs         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.platform_settings          ENABLE ROW LEVEL SECURITY;

-- Profiles: own profile OR Main Admin OR manager viewing members of own company
DROP POLICY IF EXISTS "Users can view own profile" ON public.profiles;
CREATE POLICY "Role-scoped profile view"
  ON public.profiles FOR SELECT
  USING (
    id = auth.uid()
    OR public.is_main_admin()
    OR EXISTS (
      SELECT 1 FROM public.business_members bm
      WHERE bm.user_id = profiles.id
        AND public.is_manager_of_business(bm.business_id)
    )
  );

-- Businesses: assigned members OR Main Admin
DROP POLICY IF EXISTS "Members can view their businesses" ON public.businesses;
CREATE POLICY "Role-scoped business view"
  ON public.businesses FOR SELECT
  USING (public.is_main_admin() OR public.is_business_member(id));

CREATE POLICY "Main admin can manage all businesses"
  ON public.businesses FOR ALL
  USING (public.is_main_admin())
  WITH CHECK (public.is_main_admin());

-- Vehicles: Main Admin, company manager, OR driver assigned to THAT vehicle only
DROP POLICY IF EXISTS "Members can view vehicles" ON public.vehicles;
CREATE POLICY "Role-scoped vehicle view"
  ON public.vehicles FOR SELECT
  USING (
    public.is_main_admin()
    OR public.is_manager_of_business(business_id)
    OR public.is_driver_assigned_vehicle(id)
  );

-- Trips: Main Admin, company manager, OR driver assigned to THAT trip's vehicle / driver_id
DROP POLICY IF EXISTS "Members can view trips" ON public.trips;
CREATE POLICY "Role-scoped trips view"
  ON public.trips FOR SELECT
  USING (
    public.is_main_admin()
    OR public.is_manager_of_business(business_id)
    OR (driver_id = auth.uid())
    OR public.is_driver_assigned_vehicle(vehicle_id)
  );

-- Fuel records: Main Admin, company manager, OR driver assigned to vehicle
DROP POLICY IF EXISTS "Members can view fuel records" ON public.fuel_records;
CREATE POLICY "Role-scoped fuel view"
  ON public.fuel_records FOR SELECT
  USING (
    public.is_main_admin()
    OR public.is_manager_of_business(business_id)
    OR public.is_driver_assigned_vehicle(vehicle_id)
  );

-- Expenses: Main Admin, company manager, OR driver assigned to vehicle
DROP POLICY IF EXISTS "Members can view expenses" ON public.expenses;
CREATE POLICY "Role-scoped expenses view"
  ON public.expenses FOR SELECT
  USING (
    public.is_main_admin()
    OR public.is_manager_of_business(business_id)
    OR public.is_driver_assigned_vehicle(vehicle_id)
  );

-- Driver assignments: Main Admin, manager of company, or the driver themselves
CREATE POLICY "Role-scoped assignment view"
  ON public.driver_vehicle_assignments FOR SELECT
  USING (
    public.is_main_admin()
    OR public.is_manager_of_business(business_id)
    OR driver_id = auth.uid()
  );

CREATE POLICY "Managers and main admin manage assignments"
  ON public.driver_vehicle_assignments FOR ALL
  USING (public.is_main_admin() OR public.is_manager_of_business(business_id))
  WITH CHECK (public.is_main_admin() OR public.is_manager_of_business(business_id));

-- Sessions & activity logs
CREATE POLICY "Users view own sessions or main admin views all"
  ON public.user_sessions FOR SELECT
  USING (user_id = auth.uid() OR public.is_main_admin());

CREATE POLICY "Users insert own sessions"
  ON public.user_sessions FOR INSERT
  WITH CHECK (user_id = auth.uid());

CREATE POLICY "Role-scoped activity log view"
  ON public.user_activity_logs FOR SELECT
  USING (
    user_id = auth.uid()
    OR public.is_main_admin()
    OR (business_id IS NOT NULL AND public.is_manager_of_business(business_id))
  );

CREATE POLICY "Users insert own activity logs"
  ON public.user_activity_logs FOR INSERT
  WITH CHECK (user_id = auth.uid());

-- Platform settings: ONLY Main Admin
CREATE POLICY "Main admin manages platform settings"
  ON public.platform_settings FOR ALL
  USING (public.is_main_admin())
  WITH CHECK (public.is_main_admin());

-- Audit logs: Main Admin sees ALL; Business Manager sees ONLY their assigned company
DROP POLICY IF EXISTS "Owners and admins can view audit logs" ON public.audit_logs;
CREATE POLICY "Role-scoped audit log view"
  ON public.audit_logs FOR SELECT
  USING (
    public.is_main_admin()
    OR public.is_manager_of_business(business_id)
  );
