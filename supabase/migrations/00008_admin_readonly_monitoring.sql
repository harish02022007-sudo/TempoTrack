-- =============================================================================
-- TempoTrack V1 — Migration 00008: Strict Admin Read-Only Monitoring on
-- Driver Transport & Financial Records + Support/Announcements Tables
--
-- Security Rule:
--   * Main Admin CAN: read all platform records, suspend/reactivate accounts,
--     manage platform settings, announcements & support tickets.
--   * Main Admin CANNOT: create/assign/edit/delete driver trips, trip_items,
--     payments, fuel_records, or expenses.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Enforce Admin Read-Only on driver transport & financial records
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.block_main_admin_financial_write()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND public.is_main_admin() THEN
    RAISE EXCEPTION 'Forbidden: Main Admin has read-only monitoring access to driver transport and financial records (% on %).',
      TG_OP, TG_TABLE_NAME;
  END IF;
  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_trips_block_admin_write ON public.trips;
CREATE TRIGGER trg_trips_block_admin_write
  BEFORE INSERT OR UPDATE OR DELETE ON public.trips
  FOR EACH ROW EXECUTE FUNCTION public.block_main_admin_financial_write();

DROP TRIGGER IF EXISTS trg_trip_items_block_admin_write ON public.trip_items;
CREATE TRIGGER trg_trip_items_block_admin_write
  BEFORE INSERT OR UPDATE OR DELETE ON public.trip_items
  FOR EACH ROW EXECUTE FUNCTION public.block_main_admin_financial_write();

DROP TRIGGER IF EXISTS trg_payments_block_admin_write ON public.payments;
CREATE TRIGGER trg_payments_block_admin_write
  BEFORE INSERT OR UPDATE OR DELETE ON public.payments
  FOR EACH ROW EXECUTE FUNCTION public.block_main_admin_financial_write();

DROP TRIGGER IF EXISTS trg_fuel_block_admin_write ON public.fuel_records;
CREATE TRIGGER trg_fuel_block_admin_write
  BEFORE INSERT OR UPDATE OR DELETE ON public.fuel_records
  FOR EACH ROW EXECUTE FUNCTION public.block_main_admin_financial_write();

DROP TRIGGER IF EXISTS trg_expenses_block_admin_write ON public.expenses;
CREATE TRIGGER trg_expenses_block_admin_write
  BEFORE INSERT OR UPDATE OR DELETE ON public.expenses
  FOR EACH ROW EXECUTE FUNCTION public.block_main_admin_financial_write();

-- Explicit Admin read-only SELECT policy on payments (completes monitoring access)
DROP POLICY IF EXISTS "Members can view payments" ON public.payments;
CREATE POLICY "Role-scoped payment view"
  ON public.payments FOR SELECT
  USING (
    public.is_main_admin()
    OR public.is_business_member(business_id)
  );

-- -----------------------------------------------------------------------------
-- 2. Feedback / Support Tickets & Platform Announcements (Admin Modules 12 & 13)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.support_tickets (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  subject     TEXT NOT NULL CHECK (char_length(trim(subject)) >= 3),
  message     TEXT NOT NULL CHECK (char_length(trim(message)) >= 5),
  status      TEXT NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'in_progress', 'resolved', 'closed')),
  admin_reply TEXT,
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS public.platform_announcements (
  id          UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  title       TEXT NOT NULL CHECK (char_length(trim(title)) >= 3),
  body        TEXT NOT NULL CHECK (char_length(trim(body)) >= 5),
  audience    TEXT NOT NULL DEFAULT 'all' CHECK (audience IN ('all', 'drivers')),
  is_active   BOOLEAN NOT NULL DEFAULT TRUE,
  created_by  UUID REFERENCES auth.users(id),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

ALTER TABLE public.support_tickets        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.platform_announcements ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Drivers view own tickets or admin views all"
  ON public.support_tickets FOR SELECT
  USING (user_id = auth.uid() OR public.is_main_admin());

CREATE POLICY "Users create own support tickets"
  ON public.support_tickets FOR INSERT
  WITH CHECK (user_id = auth.uid());

CREATE POLICY "Admin manages support tickets"
  ON public.support_tickets FOR UPDATE
  USING (public.is_main_admin())
  WITH CHECK (public.is_main_admin());

CREATE POLICY "Active users view active announcements"
  ON public.platform_announcements FOR SELECT
  USING (public.is_main_admin() OR (is_active = TRUE AND public.is_active_user()));

CREATE POLICY "Admin manages announcements"
  ON public.platform_announcements FOR ALL
  USING (public.is_main_admin())
  WITH CHECK (public.is_main_admin());
