-- =============================================================================
-- TempoTrack V1 — Migration 00014: Independent Custom FastAPI JWT Auth Tables
-- Forward-only, Additive, Safe & Idempotent
--
-- IMPORTANT:
--   * Does NOT drop or modify auth.users or migrations 00001-00013.
--   * Does NOT alter existing trips, payments, customers, vehicles, or profiles.
--   * Existing 2 drivers + 1 Main Admin keep their exact UUIDs & all records.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. public.app_users (1:1 authentication credentials linked to public.profiles)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.app_users (
  id                       UUID PRIMARY KEY REFERENCES public.profiles(id) ON DELETE CASCADE,
  email                    TEXT NOT NULL,
  username                 TEXT,
  password_hash            TEXT,
  is_email_verified        BOOLEAN NOT NULL DEFAULT FALSE,
  password_reset_required  BOOLEAN NOT NULL DEFAULT FALSE,
  token_version            INTEGER NOT NULL DEFAULT 1 CHECK (token_version >= 1),
  failed_login_attempts    INTEGER NOT NULL DEFAULT 0 CHECK (failed_login_attempts >= 0),
  locked_until             TIMESTAMPTZ,
  last_login_at            TIMESTAMPTZ,
  created_at               TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at               TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS uq_app_users_email_norm
  ON public.app_users (lower(btrim(email)));

CREATE UNIQUE INDEX IF NOT EXISTS uq_app_users_username_norm
  ON public.app_users (lower(btrim(username)))
  WHERE username IS NOT NULL AND btrim(username) <> '';

DROP TRIGGER IF EXISTS trg_app_users_updated_at ON public.app_users;
CREATE TRIGGER trg_app_users_updated_at
  BEFORE UPDATE ON public.app_users
  FOR EACH ROW EXECUTE FUNCTION public.handle_updated_at();

-- -----------------------------------------------------------------------------
-- 2. public.email_otps (HMAC-SHA256 hashed 6-digit OTPs — never plaintext)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.email_otps (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       UUID NOT NULL REFERENCES public.app_users(id) ON DELETE CASCADE,
  otp_hash      TEXT NOT NULL,
  purpose       TEXT NOT NULL CHECK (purpose IN ('verify_email', 'reset_password')),
  expires_at    TIMESTAMPTZ NOT NULL,
  attempts      INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
  resend_count  INTEGER NOT NULL DEFAULT 0 CHECK (resend_count >= 0),
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  used_at       TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_email_otps_active
  ON public.email_otps (user_id, purpose, created_at DESC)
  WHERE used_at IS NULL;

-- -----------------------------------------------------------------------------
-- 3. public.refresh_tokens (SHA-256 hashed rotating tokens w/ family reuse detection)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.refresh_tokens (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      UUID NOT NULL REFERENCES public.app_users(id) ON DELETE CASCADE,
  family_id    UUID NOT NULL,
  token_hash   TEXT NOT NULL UNIQUE,
  device_info  TEXT,
  expires_at   TIMESTAMPTZ NOT NULL,
  revoked_at   TIMESTAMPTZ,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_refresh_tokens_active_user
  ON public.refresh_tokens (user_id)
  WHERE revoked_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_refresh_tokens_family
  ON public.refresh_tokens (family_id);

CREATE INDEX IF NOT EXISTS idx_refresh_tokens_expires
  ON public.refresh_tokens (expires_at);

-- -----------------------------------------------------------------------------
-- 4. public.auth_audit_logs (immutable auth trail — ZERO secrets logged)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.auth_audit_logs (
  id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id       UUID REFERENCES public.app_users(id) ON DELETE SET NULL,
  event_type    TEXT NOT NULL,
  event_status  TEXT NOT NULL CHECK (event_status IN ('success', 'failure', 'blocked')),
  metadata      JSONB NOT NULL DEFAULT '{}'::jsonb,
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_auth_audit_user_time
  ON public.auth_audit_logs (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_auth_audit_event_time
  ON public.auth_audit_logs (event_type, created_at DESC);

-- Enable RLS on all 4 new auth tables (fail closed for direct anon/Data API access)
ALTER TABLE public.app_users       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.email_otps      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.refresh_tokens  ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.auth_audit_logs ENABLE ROW LEVEL SECURITY;

NOTIFY pgrst, 'reload schema';
