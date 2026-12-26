-- =============================================================================
-- TempoTrack V1 — Migration 00016: Allow Independent FastAPI Registrations
-- Forward-only, Safe & Idempotent
--
-- FIX:
--   Drops ONLY the foreign key constraint `public.profiles.id -> auth.users(id)`
--   so new Drivers can register through FastAPI JWT without creating an
--   auth.users row in Supabase Auth.
--
-- GUARANTEES:
--   * Does NOT drop or modify auth.users.
--   * Preserves ALL existing UUIDs (2 drivers + 1 Main Admin) and ALL records.
--   * Looks up the exact FK constraint name dynamically from pg_constraint.
-- =============================================================================

DO $$
DECLARE
  v_conname TEXT;
BEGIN
  SELECT con.conname
    INTO v_conname
    FROM pg_constraint con
    JOIN pg_class src ON src.oid = con.conrelid
    JOIN pg_namespace src_ns ON src_ns.oid = src.relnamespace
    JOIN pg_class tgt ON tgt.oid = con.confrelid
    JOIN pg_namespace tgt_ns ON tgt_ns.oid = tgt.relnamespace
   WHERE con.contype = 'f'
     AND src_ns.nspname = 'public'
     AND src.relname = 'profiles'
     AND tgt_ns.nspname = 'auth'
     AND tgt.relname = 'users'
   LIMIT 1;

  IF v_conname IS NOT NULL THEN
    EXECUTE format('ALTER TABLE public.profiles DROP CONSTRAINT %I', v_conname);
    RAISE NOTICE 'Dropped FK constraint public.profiles.% (now independent of auth.users).', v_conname;
  ELSE
    RAISE NOTICE 'No public.profiles -> auth.users FK constraint found (already detached).';
  END IF;
END;
$$;

NOTIFY pgrst, 'reload schema';
