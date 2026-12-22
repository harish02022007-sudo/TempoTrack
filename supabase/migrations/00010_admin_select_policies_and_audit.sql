-- =============================================================================
-- TempoTrack V1 — Migration 00010: Admin SELECT-Only RLS on companies &
-- trip_items + Business-Independent Audit Logs (Safe, Idempotent)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Ensure Main Admin can SELECT companies & trip_items (read-only monitoring)
--    Fixes missing pickup/destination company names & goods items on Admin UI.
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "Members can view companies" ON public.companies;
DROP POLICY IF EXISTS "Role-scoped company view" ON public.companies;
CREATE POLICY "Role-scoped company view"
  ON public.companies FOR SELECT
  USING (public.is_main_admin() OR public.is_business_member(business_id));

DROP POLICY IF EXISTS "Members can view trip items" ON public.trip_items;
DROP POLICY IF EXISTS "Role-scoped trip items view" ON public.trip_items;
CREATE POLICY "Role-scoped trip items view"
  ON public.trip_items FOR SELECT
  USING (
    public.is_main_admin()
    OR public.is_business_member(business_id)
  );

-- -----------------------------------------------------------------------------
-- 2. Allow platform-wide audit_logs independent of legacy business_id
-- -----------------------------------------------------------------------------
ALTER TABLE public.audit_logs
  ALTER COLUMN business_id DROP NOT NULL;

-- Ensure Admin can also read all business_members (read-only) for diagnostics
DROP POLICY IF EXISTS "Members can view fellow members" ON public.business_members;
DROP POLICY IF EXISTS "Role-scoped member view" ON public.business_members;
CREATE POLICY "Role-scoped member view"
  ON public.business_members FOR SELECT
  USING (public.is_main_admin() OR public.is_business_member(business_id));

-- -----------------------------------------------------------------------------
-- 3. Ensure vehicle SELECT policy also honors direct V1 owner_user_id
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "Role-scoped vehicle view" ON public.vehicles;
CREATE POLICY "Role-scoped vehicle view"
  ON public.vehicles FOR SELECT
  USING (
    public.is_main_admin()
    OR owner_user_id = auth.uid()
    OR public.is_manager_of_business(business_id)
    OR public.is_driver_assigned_vehicle(id)
  );
