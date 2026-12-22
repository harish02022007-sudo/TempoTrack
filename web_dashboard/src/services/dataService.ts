import { supabase } from '../lib/supabase';

export interface ActiveBusiness {
  id: string;
  name: string;
  location: string;
  role: string;
}

/**
 * Loads the authenticated user's active business membership from Supabase.
 * Respects RLS policies automatically.
 */
export async function fetchActiveBusiness(): Promise<ActiveBusiness | null> {
  if (!supabase) return null;

  const { data: userData, error: userErr } = await supabase.auth.getUser();
  if (userErr || !userData.user) return null;

  const { data, error } = await supabase
    .from('business_members')
    .select('business_id, role, businesses(id, name, location)')
    .eq('user_id', userData.user.id)
    .eq('is_active', true)
    .limit(1)
    .maybeSingle();

  if (error || !data) return null;

  const biz = data.businesses as unknown as { id: string; name: string; location: string } | null;
  if (!biz) return null;

  return {
    id: biz.id,
    name: biz.name,
    location: biz.location,
    role: data.role as string,
  };
}

/**
 * Atomically creates a business and assigns the calling user as 'owner'
 * via our audited SECURITY DEFINER PostgreSQL RPC (migration 00004).
 */
export async function createFirstBusiness(
  name: string,
  location = 'Tamil Nadu, India'
): Promise<string> {
  if (!supabase) throw new Error('Supabase is not configured.');

  const { data, error } = await supabase.rpc('create_business_with_owner', {
    p_name: name,
    p_location: location,
  });
  if (error) throw error;
  return data as string;
}

/**
 * Calls the PostgreSQL get_financial_summary RPC so web and mobile reports
 * always use the exact same server-validated financial calculations.
 */
export async function fetchFinancialSummary(
  businessId: string,
  startDate: string,
  endDate: string
) {
  if (!supabase) return null;

  const { data, error } = await supabase.rpc('get_financial_summary', {
    p_business_id: businessId,
    p_start_date: startDate,
    p_end_date: endDate,
  });
  if (error) throw error;
  return Array.isArray(data) ? data[0] ?? null : data;
}
