-- =============================================================================
-- TempoTrack V1 — Migration 00009: Admin Audit Suspend RPC, Vehicle Ownership
-- & Sync Logs (Safe, Non-Destructive, Idempotent)
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Direct owner_user_id on vehicles (V1 driver ownership — no assignment needed)
-- -----------------------------------------------------------------------------
ALTER TABLE public.vehicles
  ADD COLUMN IF NOT EXISTS owner_user_id UUID REFERENCES public.profiles(id);

CREATE INDEX IF NOT EXISTS idx_vehicles_owner_user ON public.vehicles(owner_user_id) WHERE deleted_at IS NULL;

-- -----------------------------------------------------------------------------
-- 2. Secure Audited Admin RPC: Suspend / Reactivate Driver Account
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.admin_set_driver_status(
  p_driver_id UUID,
  p_is_active BOOLEAN,
  p_reason    TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_admin_id   UUID := auth.uid();
  v_prev       BOOLEAN;
  v_role       TEXT;
  v_biz_id     UUID;
BEGIN
  IF v_admin_id IS NULL OR NOT public.is_main_admin() THEN
    RAISE EXCEPTION 'Forbidden: Only Main Admin can suspend or reactivate driver accounts.';
  END IF;

  SELECT platform_role, is_active
    INTO v_role, v_prev
    FROM public.profiles
   WHERE id = p_driver_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Driver account % not found.', p_driver_id;
  END IF;

  IF v_role = 'main_admin' THEN
    RAISE EXCEPTION 'Forbidden: Main Admin cannot suspend the Main Admin account.';
  END IF;

  UPDATE public.profiles
     SET is_active = p_is_active,
         updated_at = NOW()
   WHERE id = p_driver_id;

  -- Locate any associated business_id for audit_logs FK (fallback to first business if present)
  SELECT business_id INTO v_biz_id
    FROM public.business_members
   WHERE user_id = p_driver_id
   LIMIT 1;

  IF v_biz_id IS NULL THEN
    SELECT id INTO v_biz_id FROM public.businesses LIMIT 1;
  END IF;

  IF v_biz_id IS NOT NULL THEN
    INSERT INTO public.audit_logs (
      business_id, entity_type, entity_id, action, old_data, new_data, actor_id
    ) VALUES (
      v_biz_id,
      'profiles',
      p_driver_id,
      'UPDATE',
      jsonb_build_object('is_active', v_prev),
      jsonb_build_object(
        'is_active', p_is_active,
        'status_change', CASE WHEN p_is_active THEN 'REACTIVATED' ELSE 'SUSPENDED' END,
        'reason', COALESCE(NULLIF(trim(p_reason), ''), 'No reason provided')
      ),
      v_admin_id
    );
  END IF;

  INSERT INTO public.user_activity_logs (user_id, event_type, description, metadata)
  VALUES (
    p_driver_id,
    CASE WHEN p_is_active THEN 'ACCOUNT_REACTIVATED' ELSE 'ACCOUNT_SUSPENDED' END,
    CASE WHEN p_is_active THEN 'Account reactivated by Main Admin' ELSE 'Account suspended by Main Admin' END,
    jsonb_build_object('actor_id', v_admin_id, 'reason', COALESCE(NULLIF(trim(p_reason), ''), ''))
  );
END;
$$;

REVOKE ALL ON FUNCTION public.admin_set_driver_status(UUID, BOOLEAN, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_set_driver_status(UUID, BOOLEAN, TEXT) TO authenticated;

-- -----------------------------------------------------------------------------
-- 3. Real Sync Monitoring Table (connected by Flutter sync engine)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.sync_logs (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  driver_id      UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  entity_type    TEXT NOT NULL,
  entity_id      UUID,
  operation      TEXT NOT NULL,
  status         TEXT NOT NULL CHECK (status IN ('success', 'failed', 'pending', 'conflict')),
  retry_count    INTEGER NOT NULL DEFAULT 0 CHECK (retry_count >= 0),
  error_message  TEXT,
  device_info    TEXT,
  synced_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_sync_logs_driver_time ON public.sync_logs(driver_id, synced_at DESC);
CREATE INDEX IF NOT EXISTS idx_sync_logs_status ON public.sync_logs(status);

ALTER TABLE public.sync_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Drivers view own sync logs or admin views all" ON public.sync_logs;
CREATE POLICY "Drivers view own sync logs or admin views all"
  ON public.sync_logs FOR SELECT
  USING (driver_id = auth.uid() OR public.is_main_admin());

DROP POLICY IF EXISTS "Drivers insert own sync logs" ON public.sync_logs;
CREATE POLICY "Drivers insert own sync logs"
  ON public.sync_logs FOR INSERT
  WITH CHECK (driver_id = auth.uid() AND public.is_active_user());

-- -----------------------------------------------------------------------------
-- 4. Safe Default Non-Secret Platform Settings
-- -----------------------------------------------------------------------------
INSERT INTO public.platform_settings (key, value) VALUES
  ('platform_name', '"TempoTrack"'::JSONB),
  ('default_language', '"en"'::JSONB),
  ('maintenance_mode', 'false'::JSONB),
  ('app_version', '"1.0.0"'::JSONB)
ON CONFLICT (key) DO NOTHING;
