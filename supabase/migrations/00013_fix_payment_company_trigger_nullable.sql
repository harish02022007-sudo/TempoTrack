-- =============================================================================
-- TempoTrack V1 — Migration 00013: Allow NULL company_id in Payment Trigger
-- Forward-only, Safe & Idempotent
--
-- Fixes:
--   enforce_same_business_payment_company() from migration 00004 rejected
--   flexible / one-time customer payments where company_id IS NULL.
--   Now validates company ownership ONLY when NEW.company_id IS NOT NULL.
-- =============================================================================

CREATE OR REPLACE FUNCTION public.enforce_same_business_payment_company()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.company_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.companies
     WHERE id = NEW.company_id AND business_id = NEW.business_id
  ) THEN
    RAISE EXCEPTION 'Payment company does not belong to the specified business.';
  END IF;
  RETURN NEW;
END;
$$;

-- Ensure payments.company_id is nullable (idempotent guard)
ALTER TABLE public.payments
  ALTER COLUMN company_id DROP NOT NULL;

NOTIFY pgrst, 'reload schema';
