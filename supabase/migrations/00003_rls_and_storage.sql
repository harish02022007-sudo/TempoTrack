-- =============================================================================
-- TempoTrack — Migration 00003: Auth Trigger, Row Level Security & Storage
-- Strict business isolation: users can ONLY access businesses they belong to.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Auto-create profile row when a new auth user signs up
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name, preferred_language)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data ->> 'full_name', split_part(NEW.email, '@', 1)),
    COALESCE(NEW.raw_user_meta_data ->> 'preferred_language', 'en')
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- -----------------------------------------------------------------------------
-- 2. Security helper functions (used by RLS policies)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_business_member(p_business_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.business_members bm
    WHERE bm.business_id = p_business_id
      AND bm.user_id = auth.uid()
      AND bm.is_active = TRUE
  );
$$;

CREATE OR REPLACE FUNCTION public.has_business_role(p_business_id UUID, p_roles TEXT[])
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public.business_members bm
    WHERE bm.business_id = p_business_id
      AND bm.user_id = auth.uid()
      AND bm.is_active = TRUE
      AND bm.role = ANY(p_roles)
  );
$$;

-- -----------------------------------------------------------------------------
-- 3. Enable RLS on ALL 12 tables
-- -----------------------------------------------------------------------------
ALTER TABLE public.profiles         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.businesses       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.business_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vehicles         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.companies        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.trips            ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.trip_items       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.payments         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fuel_records     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.expenses         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attachments      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs       ENABLE ROW LEVEL SECURITY;

-- profiles
CREATE POLICY "Users can view own profile"
  ON public.profiles FOR SELECT USING (id = auth.uid());
CREATE POLICY "Users can update own profile"
  ON public.profiles FOR UPDATE USING (id = auth.uid());

-- businesses
CREATE POLICY "Members can view their businesses"
  ON public.businesses FOR SELECT USING (public.is_business_member(id));
CREATE POLICY "Owners and admins can update their business"
  ON public.businesses FOR UPDATE USING (public.has_business_role(id, ARRAY['owner', 'admin']));

-- business_members
CREATE POLICY "Members can view fellow members"
  ON public.business_members FOR SELECT USING (public.is_business_member(business_id));
CREATE POLICY "Owners and admins can manage members"
  ON public.business_members FOR ALL
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']))
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']));

-- vehicles
CREATE POLICY "Members can view vehicles"
  ON public.vehicles FOR SELECT USING (public.is_business_member(business_id));
CREATE POLICY "Owners and admins can manage vehicles"
  ON public.vehicles FOR ALL
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']))
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']));

-- companies
CREATE POLICY "Members can view companies"
  ON public.companies FOR SELECT USING (public.is_business_member(business_id));
CREATE POLICY "Members can insert companies"
  ON public.companies FOR INSERT WITH CHECK (public.is_business_member(business_id));
CREATE POLICY "Owners and admins can update companies"
  ON public.companies FOR UPDATE
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']))
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']));

-- trips
CREATE POLICY "Members can view trips"
  ON public.trips FOR SELECT USING (public.is_business_member(business_id));
CREATE POLICY "Members can insert trips"
  ON public.trips FOR INSERT WITH CHECK (public.is_business_member(business_id));
CREATE POLICY "Members can update trips"
  ON public.trips FOR UPDATE
  USING (public.is_business_member(business_id))
  WITH CHECK (public.is_business_member(business_id));

-- trip_items
CREATE POLICY "Members can view trip items"
  ON public.trip_items FOR SELECT USING (public.is_business_member(business_id));
CREATE POLICY "Members can manage trip items"
  ON public.trip_items FOR ALL
  USING (public.is_business_member(business_id))
  WITH CHECK (public.is_business_member(business_id));

-- payments (no hard DELETE policy — use soft delete via UPDATE by owner/admin)
CREATE POLICY "Members can view payments"
  ON public.payments FOR SELECT USING (public.is_business_member(business_id));
CREATE POLICY "Members can insert payments"
  ON public.payments FOR INSERT WITH CHECK (public.is_business_member(business_id));
CREATE POLICY "Owners and admins can update payments"
  ON public.payments FOR UPDATE
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']))
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']));

-- fuel_records
CREATE POLICY "Members can view fuel records"
  ON public.fuel_records FOR SELECT USING (public.is_business_member(business_id));
CREATE POLICY "Members can insert fuel records"
  ON public.fuel_records FOR INSERT WITH CHECK (public.is_business_member(business_id));
CREATE POLICY "Owners and admins can update fuel records"
  ON public.fuel_records FOR UPDATE
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']))
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']));

-- expenses
CREATE POLICY "Members can view expenses"
  ON public.expenses FOR SELECT USING (public.is_business_member(business_id));
CREATE POLICY "Members can insert expenses"
  ON public.expenses FOR INSERT WITH CHECK (public.is_business_member(business_id));
CREATE POLICY "Owners and admins can update expenses"
  ON public.expenses FOR UPDATE
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']))
  WITH CHECK (public.has_business_role(business_id, ARRAY['owner', 'admin']));

-- attachments
CREATE POLICY "Members can view attachments"
  ON public.attachments FOR SELECT USING (public.is_business_member(business_id));
CREATE POLICY "Members can insert attachments"
  ON public.attachments FOR INSERT WITH CHECK (public.is_business_member(business_id));

-- audit_logs (read-only to owners & admins; written exclusively by SECURITY DEFINER trigger)
CREATE POLICY "Owners and admins can view audit logs"
  ON public.audit_logs FOR SELECT
  USING (public.has_business_role(business_id, ARRAY['owner', 'admin']));

-- -----------------------------------------------------------------------------
-- 4. Private Storage Bucket for Receipt Images ({business_id}/...)
-- -----------------------------------------------------------------------------
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'receipts',
  'receipts',
  FALSE,
  5242880,
  ARRAY['image/jpeg', 'image/png', 'image/webp', 'application/pdf']
)
ON CONFLICT (id) DO NOTHING;

CREATE POLICY "Members can view receipts in their business folder"
  ON storage.objects FOR SELECT
  USING (
    bucket_id = 'receipts'
    AND (storage.foldername(name))[1] IS NOT NULL
    AND public.is_business_member(((storage.foldername(name))[1])::UUID)
  );

CREATE POLICY "Members can upload receipts to their business folder"
  ON storage.objects FOR INSERT
  WITH CHECK (
    bucket_id = 'receipts'
    AND (storage.foldername(name))[1] IS NOT NULL
    AND public.is_business_member(((storage.foldername(name))[1])::UUID)
  );
