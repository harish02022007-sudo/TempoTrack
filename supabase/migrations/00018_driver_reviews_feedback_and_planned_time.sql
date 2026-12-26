-- =============================================================================
-- TempoTrack V1 — Migration 00018: Planned Trip Reminder Timestamp &
-- Driver Reviews / Ratings / Feedback Table
-- Forward-only, Additive, Safe & Idempotent
-- =============================================================================

-- 1. Add timezone-exact planned_at timestamp on public.trips for 1-hour reminders
--    (keeps existing trip_date and start_time intact).
ALTER TABLE public.trips
  ADD COLUMN IF NOT EXISTS planned_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_trips_planned_at
  ON public.trips (planned_at)
  WHERE deleted_at IS NULL AND status = 'Planned' AND planned_at IS NOT NULL;

-- 2. Driver Reviews, Ratings (1-5 stars) & Feedback Table
CREATE TABLE IF NOT EXISTS public.driver_feedback (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  driver_id      UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  feedback_type  TEXT NOT NULL DEFAULT 'feedback'
                   CHECK (feedback_type IN ('review', 'feedback', 'suggestion', 'bug')),
  rating         INTEGER CHECK (rating IS NULL OR (rating >= 1 AND rating <= 5)),
  subject        TEXT NOT NULL CHECK (char_length(btrim(subject)) >= 2),
  message        TEXT NOT NULL CHECK (char_length(btrim(message)) >= 3),
  status         TEXT NOT NULL DEFAULT 'open'
                   CHECK (status IN ('open', 'reviewed', 'resolved')),
  admin_reply    TEXT,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_driver_feedback_driver_time
  ON public.driver_feedback (driver_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_driver_feedback_rating_type
  ON public.driver_feedback (feedback_type, rating, status);

DROP TRIGGER IF EXISTS trg_driver_feedback_updated_at ON public.driver_feedback;
CREATE TRIGGER trg_driver_feedback_updated_at
  BEFORE UPDATE ON public.driver_feedback
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

ALTER TABLE public.driver_feedback ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Drivers view own feedback or admin views all" ON public.driver_feedback;
CREATE POLICY "Drivers view own feedback or admin views all"
  ON public.driver_feedback FOR SELECT
  USING (driver_id = auth.uid() OR public.is_main_admin());

DROP POLICY IF EXISTS "Drivers insert own feedback" ON public.driver_feedback;
CREATE POLICY "Drivers insert own feedback"
  ON public.driver_feedback FOR INSERT
  WITH CHECK (driver_id = auth.uid());

DROP POLICY IF EXISTS "Admin updates feedback" ON public.driver_feedback;
CREATE POLICY "Admin updates feedback"
  ON public.driver_feedback FOR UPDATE
  USING (public.is_main_admin())
  WITH CHECK (public.is_main_admin());

NOTIFY pgrst, 'reload schema';
