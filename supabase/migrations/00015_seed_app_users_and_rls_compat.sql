-- =============================================================================
-- TempoTrack V1 — Migration 00015: Safe Existing-User Seed + RLS Helper +
-- Missing Admin Read-Only Triggers (companies & vehicles)
-- Forward-only, Idempotent, ZERO Data Loss
--
-- PREREQUISITE:
--   Run Migration 00014_custom_auth_tables.sql first.
--
-- GUARANTEES:
--   * Preserves ALL existing UUIDs (2 drivers + 1 Main Admin + inactive users).
--   * Preserves ALL trips, payments, customers, fuel_records, expenses & history.
--   * Existing users do a one-time email OTP password setup on first JWT login.
--   * Keeps auth.users intact so existing Supabase Auth sessions keep working.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Pre-flight blocker check (HALTS migration if any critical anomaly exists)
-- -----------------------------------------------------------------------------
DO $$
DECLARE
  v_bad_emails INT;
  v_dup_emails INT;
  v_bad_roles  INT;
  v_orphans    INT;
BEGIN
  SELECT COUNT(*) INTO v_bad_emails
    FROM auth.users
    WHERE email IS NULL
      OR btrim(email) = ''
      OR btrim(email) !~* '^[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}$';

  IF v_bad_emails > 0 THEN
    RAISE EXCEPTION 'Migration halted: % auth.users row(s) have missing/invalid email.', v_bad_emails;
  END IF;

  SELECT COUNT(*) INTO v_dup_emails
    FROM (
      SELECT lower(btrim(email))
        FROM auth.users
        GROUP BY lower(btrim(email))
      HAVING COUNT(*) > 1
    ) d;

  IF v_dup_emails > 0 THEN
    RAISE EXCEPTION 'Migration halted: % duplicate normalized email group(s) found in auth.users.', v_dup_emails;
  END IF;

  SELECT COUNT(*) INTO v_bad_roles
    FROM public.profiles
    WHERE platform_role IS NULL OR platform_role NOT IN ('main_admin', 'driver');

  IF v_bad_roles > 0 THEN
    RAISE EXCEPTION 'Migration halted: % profiles row(s) have NULL or unexpected platform_role.', v_bad_roles;
  END IF;

  SELECT COUNT(*) INTO v_orphans
    FROM public.profiles p
    LEFT JOIN auth.users u ON u.id = p.id
    WHERE u.id IS NULL;

  IF v_orphans > 0 THEN
    RAISE EXCEPTION 'Migration halted: % orphaned profiles row(s) have no matching auth.users row.', v_orphans;
  END IF;
END;
$$;

-- -----------------------------------------------------------------------------
-- 2. Seed existing users into public.app_users preserving EXACT UUIDs
--    (No silent ON CONFLICT DO NOTHING — fails loudly on unexpected conflict.)
-- -----------------------------------------------------------------------------
INSERT INTO public.app_users (
  id,
  email,
  password_hash,
  is_email_verified,
  password_reset_required,
  token_version
)
SELECT
  p.id,
  lower(btrim(u.email)),
  NULL,        -- One-time email OTP password setup required on first JWT login
  FALSE,
  TRUE,
  1
FROM public.profiles p
JOIN auth.users u ON u.id = p.id
WHERE NOT EXISTS (
  SELECT 1 FROM public.app_users a WHERE a.id = p.id
);

-- -----------------------------------------------------------------------------
-- 3. Compatibility identity helper (FastAPI SET LOCAL OR fallback auth.uid())
--    SECURITY DEFINER allows restricted tempotrack_api role to stay blocked
--    from reading auth.* tables while staged Supabase Auth continues working.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.current_app_user_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, auth
AS $$
  SELECT COALESCE(
    NULLIF(current_setting('app.current_user_id', true), '')::uuid,
    auth.uid()
  );
$$;

REVOKE ALL ON FUNCTION public.current_app_user_id() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.current_app_user_id() TO authenticated;

-- -----------------------------------------------------------------------------
-- 4. Close the 2 missing Admin read-only triggers (companies & vehicles)
-- -----------------------------------------------------------------------------
DROP TRIGGER IF EXISTS trg_companies_block_admin_write ON public.companies;
CREATE TRIGGER trg_companies_block_admin_write
  BEFORE INSERT OR UPDATE OR DELETE ON public.companies
  FOR EACH ROW EXECUTE FUNCTION public.block_main_admin_financial_write();

DROP TRIGGER IF EXISTS trg_vehicles_block_admin_write ON public.vehicles;
CREATE TRIGGER trg_vehicles_block_admin_write
  BEFORE INSERT OR UPDATE OR DELETE ON public.vehicles
  FOR EACH ROW EXECUTE FUNCTION public.block_main_admin_financial_write();

NOTIFY pgrst, 'reload schema';
