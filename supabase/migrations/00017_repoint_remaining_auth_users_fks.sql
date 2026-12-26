-- =============================================================================
-- TempoTrack V1 — Migration 00017: Re-point ALL Remaining auth.users FKs
-- to public.profiles(id) for Fully Independent FastAPI JWT Users
-- Forward-only, Safe, Dynamic & Idempotent
--
-- FIX:
--   Migration 00016 detached public.profiles.id -> auth.users(id).
--   This migration re-points ALL remaining FK columns (created_by, updated_by,
--   uploaded_by, actor_id, assigned_by, invited_by) from auth.users(id) to
--   public.profiles(id) so newly registered FastAPI JWT drivers (like Karthick)
--   can sync companies, trips, payments, fuel, and expenses without FK errors.
--
-- GUARANTEES:
--   * Does NOT drop or modify auth.users.
--   * Preserves ALL existing UUIDs and historical records.
-- =============================================================================

DO $$
DECLARE
  rec RECORD;
BEGIN
  FOR rec IN
    SELECT con.conname AS constraint_name,
           src_ns.nspname AS source_schema,
           src.relname AS source_table,
           a.attname AS source_column
      FROM pg_constraint con
      JOIN pg_class src ON src.oid = con.conrelid
      JOIN pg_namespace src_ns ON src_ns.oid = src.relnamespace
      JOIN pg_class tgt ON tgt.oid = con.confrelid
      JOIN pg_namespace tgt_ns ON tgt_ns.oid = tgt.relnamespace
      JOIN LATERAL unnest(con.conkey) WITH ORDINALITY AS ck(attnum, ord) ON TRUE
      JOIN pg_attribute a ON a.attrelid = src.oid AND a.attnum = ck.attnum
     WHERE con.contype = 'f'
       AND src_ns.nspname = 'public'
       AND tgt_ns.nspname = 'auth'
       AND tgt.relname = 'users'
       AND NOT (src.relname = 'profiles' AND a.attname = 'id')
  LOOP
    EXECUTE format(
      'ALTER TABLE %I.%I DROP CONSTRAINT %I',
      rec.source_schema, rec.source_table, rec.constraint_name
    );
    EXECUTE format(
      'ALTER TABLE %I.%I ADD CONSTRAINT %I FOREIGN KEY (%I) REFERENCES public.profiles(id)',
      rec.source_schema, rec.source_table, rec.constraint_name, rec.source_column
    );
    RAISE NOTICE 'Re-pointed %.%.% (%) -> public.profiles(id)',
      rec.source_schema, rec.source_table, rec.source_column, rec.constraint_name;
  END LOOP;
END;
$$;

NOTIFY pgrst, 'reload schema';
