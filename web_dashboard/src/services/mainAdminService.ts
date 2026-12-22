import { supabase } from '../lib/supabase';
import type { UserRole } from '../types';

export interface PlatformBusinessRow {
  id: string;
  name: string;
  businessType: 'company' | 'independent';
  location: string;
  isActive: boolean;
  createdAt: string;
  vehicleCount: number;
  memberCount: number;
  tripRevenue: number;
}

export interface PlatformUserRow {
  id: string;
  fullName: string;
  phone: string;
  platformRole: UserRole;
  isActive: boolean;
  preferredLanguage: string;
  createdAt: string;
  companyNames: string[];
}

export interface PlatformAuditRow {
  id: string;
  entityType: string;
  entityId: string;
  action: string;
  actorId: string | null;
  createdAt: string;
  summary: string;
}

export interface PlatformSessionRow {
  id: string;
  userId: string;
  userName: string;
  loginAt: string;
  logoutAt: string | null;
  isActive: boolean;
  userAgent: string;
}

export interface PlatformOverviewData {
  businesses: PlatformBusinessRow[];
  users: PlatformUserRow[];
  vehiclesCount: number;
  auditLogs: PlatformAuditRow[];
  sessions: PlatformSessionRow[];
  fetchedAt: Date;
}

export async function fetchUserPlatformRole(userId: string): Promise<UserRole | null> {
  if (!supabase) return null;
  const { data, error } = await supabase
    .from('profiles')
    .select('platform_role')
    .eq('id', userId)
    .maybeSingle();
  if (error || !data?.platform_role) return null;
  return data.platform_role as UserRole;
}

export async function fetchPlatformOverview(): Promise<PlatformOverviewData> {
  if (!supabase) {
    throw new Error('Supabase is not configured.');
  }

  const [bizRes, profRes, memRes, vehRes, auditRes, sessRes, tripRes] = await Promise.all([
    supabase
      .from('businesses')
      .select('id, name, business_type, location, is_active, created_at')
      .is('deleted_at', null)
      .order('created_at', { ascending: false }),
    supabase
      .from('profiles')
      .select('id, full_name, phone, platform_role, is_active, preferred_language, created_at')
      .order('created_at', { ascending: false }),
    supabase
      .from('business_members')
      .select('business_id, user_id, role, is_active'),
    supabase
      .from('vehicles')
      .select('id, business_id')
      .is('deleted_at', null),
    supabase
      .from('audit_logs')
      .select('id, entity_type, entity_id, action, actor_id, created_at, new_data')
      .order('created_at', { ascending: false })
      .limit(50),
    supabase
      .from('user_sessions')
      .select('id, user_id, login_at, logout_at, is_active, user_agent')
      .order('login_at', { ascending: false })
      .limit(30),
    supabase
      .from('trips')
      .select('business_id, total_revenue, status')
      .is('deleted_at', null)
      .eq('status', 'Completed'),
  ]);

  if (bizRes.error) throw bizRes.error;
  if (profRes.error) throw profRes.error;

  const members = memRes.data ?? [];
  const vehicles = vehRes.data ?? [];
  const trips = tripRes.data ?? [];
  const bizRows = bizRes.data ?? [];
  const profRows = profRes.data ?? [];

  const bizNameMap = new Map<string, string>();
  for (const b of bizRows) bizNameMap.set(b.id as string, b.name as string);

  const profNameMap = new Map<string, string>();
  for (const p of profRows) profNameMap.set(p.id as string, (p.full_name as string) || 'User');

  const businesses: PlatformBusinessRow[] = bizRows.map((b) => {
    const id = b.id as string;
    const rev = trips
      .filter((t) => t.business_id === id)
      .reduce((sum, t) => sum + Number(t.total_revenue ?? 0), 0);
    return {
      id,
      name: b.name as string,
      businessType: (b.business_type as 'company' | 'independent') ?? 'company',
      location: (b.location as string) ?? 'Tamil Nadu',
      isActive: Boolean(b.is_active),
      createdAt: b.created_at as string,
      vehicleCount: vehicles.filter((v) => v.business_id === id).length,
      memberCount: members.filter((m) => m.business_id === id && m.is_active).length,
      tripRevenue: rev,
    };
  });

  const users: PlatformUserRow[] = profRows.map((p) => {
    const id = p.id as string;
    const companyNames = members
      .filter((m) => m.user_id === id && m.is_active)
      .map((m) => bizNameMap.get(m.business_id as string) ?? 'Unknown');
    return {
      id,
      fullName: (p.full_name as string) || 'Unnamed User',
      phone: (p.phone as string) ?? '',
      platformRole: (p.platform_role as UserRole) ?? 'driver',
      isActive: Boolean(p.is_active),
      preferredLanguage: (p.preferred_language as string) ?? 'en',
      createdAt: p.created_at as string,
      companyNames,
    };
  });

  const auditLogs: PlatformAuditRow[] = (auditRes.data ?? []).map((a) => ({
    id: a.id as string,
    entityType: a.entity_type as string,
    entityId: a.entity_id as string,
    action: a.action as string,
    actorId: (a.actor_id as string | null) ?? null,
    createdAt: a.created_at as string,
    summary: a.new_data ? JSON.stringify(a.new_data).slice(0, 90) : '',
  }));

  const sessions: PlatformSessionRow[] = (sessRes.data ?? []).map((s) => ({
    id: s.id as string,
    userId: s.user_id as string,
    userName: profNameMap.get(s.user_id as string) ?? 'User',
    loginAt: s.login_at as string,
    logoutAt: (s.logout_at as string | null) ?? null,
    isActive: Boolean(s.is_active),
    userAgent: (s.user_agent as string) ?? 'Browser / App',
  }));

  return {
    businesses,
    users,
    vehiclesCount: vehicles.length,
    auditLogs,
    sessions,
    fetchedAt: new Date(),
  };
}

export async function adminSetDriverStatus(
  driverId: string,
  isActive: boolean,
  reason?: string
) {
  if (!supabase) throw new Error('Supabase is not configured.');
  const { error } = await supabase.rpc('admin_set_driver_status', {
    p_driver_id: driverId,
    p_is_active: isActive,
    p_reason: reason ?? null,
  });
  if (error) throw error;
}

export async function fetchPlatformSettings(): Promise<Record<string, string>> {
  if (!supabase) return {};
  const { data, error } = await supabase.from('platform_settings').select('key, value');
  if (error) throw error;
  const out: Record<string, string> = {};
  for (const row of data ?? []) {
    const val = row.value;
    out[row.key as string] = typeof val === 'string' ? val : JSON.stringify(val);
  }
  return out;
}

export async function updatePlatformSetting(key: string, value: string | boolean) {
  if (!supabase) throw new Error('Supabase is not configured.');
  const { data: userData } = await supabase.auth.getUser();
  const { error } = await supabase.from('platform_settings').upsert({
    key,
    value,
    updated_by: userData.user?.id ?? null,
    updated_at: new Date().toISOString(),
  });
  if (error) throw error;
}

export interface SyncLogRow {
  id: string;
  driverId: string;
  driverName: string;
  entityType: string;
  operation: string;
  status: 'success' | 'failed' | 'pending' | 'conflict';
  retryCount: number;
  errorMessage: string | null;
  deviceInfo: string | null;
  syncedAt: string;
}

export async function fetchSyncLogs(): Promise<SyncLogRow[]> {
  if (!supabase) return [];
  const [syncRes, profRes] = await Promise.all([
    supabase
      .from('sync_logs')
      .select('id, driver_id, entity_type, operation, status, retry_count, error_message, device_info, synced_at')
      .order('synced_at', { ascending: false })
      .limit(100),
    supabase.from('profiles').select('id, full_name'),
  ]);
  if (syncRes.error) throw syncRes.error;
  const names = new Map<string, string>();
  for (const p of profRes.data ?? []) names.set(p.id as string, (p.full_name as string) || 'Driver');
  return (syncRes.data ?? []).map((r) => ({
    id: r.id as string,
    driverId: r.driver_id as string,
    driverName: names.get(r.driver_id as string) ?? 'Driver',
    entityType: r.entity_type as string,
    operation: r.operation as string,
    status: r.status as SyncLogRow['status'],
    retryCount: Number(r.retry_count ?? 0),
    errorMessage: (r.error_message as string | null) ?? null,
    deviceInfo: (r.device_info as string | null) ?? null,
    syncedAt: r.synced_at as string,
  }));
}

// -----------------------------------------------------------------------------
// V1 Database-Side Aggregates (NEVER capped at 200 rows)
// -----------------------------------------------------------------------------
export interface V1AdminOverview {
  totalDrivers: number;
  activeDrivers: number;
  inactiveDrivers: number;
  totalVehicles: number;
  totalTrips: number;
  completedTrips: number;
  totalDistanceKm: number;
  revenueEarned: number;
  cashCollected: number;
  outstandingPayments: number;
  dieselPurchases: number;
  maintenanceExpenses: number;
  otherExpenses: number;
  totalExpenses: number;
  operatingProfit: number;
}

export async function fetchV1AdminOverview(
  startDate: string,
  endDate: string
): Promise<V1AdminOverview | null> {
  if (!supabase) return null;
  const { data, error } = await supabase.rpc('get_v1_admin_overview', {
    p_start_date: startDate,
    p_end_date: endDate,
  });
  if (error) throw error;
  const row = Array.isArray(data) ? data[0] : data;
  if (!row) return null;
  return {
    totalDrivers: Number(row.total_drivers ?? 0),
    activeDrivers: Number(row.active_drivers ?? 0),
    inactiveDrivers: Number(row.inactive_drivers ?? 0),
    totalVehicles: Number(row.total_vehicles ?? 0),
    totalTrips: Number(row.total_trips ?? 0),
    completedTrips: Number(row.completed_trips ?? 0),
    totalDistanceKm: Number(row.total_distance_km ?? 0),
    revenueEarned: Number(row.revenue_earned ?? 0),
    cashCollected: Number(row.cash_collected ?? 0),
    outstandingPayments: Number(row.outstanding_payments ?? 0),
    dieselPurchases: Number(row.diesel_purchases ?? 0),
    maintenanceExpenses: Number(row.maintenance_expenses ?? 0),
    otherExpenses: Number(row.other_expenses ?? 0),
    totalExpenses: Number(row.total_expenses ?? 0),
    operatingProfit: Number(row.operating_profit ?? 0),
  };
}

export interface AdminVehicleRow {
  id: string;
  ownerUserId: string | null;
  registrationNo: string;
  vehicleName: string;
  vehicleType: string;
  fuelType: string;
  isActive: boolean;
  ownerName: string;
  ownerPhone: string;
}

export async function fetchAdminVehicles(): Promise<AdminVehicleRow[]> {
  if (!supabase) return [];
  const [vehRes, profRes] = await Promise.all([
    supabase
      .from('vehicles')
      .select('id, owner_user_id, registration_no, vehicle_name, vehicle_type, fuel_type, is_active')
      .is('deleted_at', null)
      .order('created_at', { ascending: false }),
    supabase.from('profiles').select('id, full_name, phone'),
  ]);
  if (vehRes.error) throw vehRes.error;

  const profMap = new Map<string, { name: string; phone: string }>();
  for (const p of profRes.data ?? []) {
    profMap.set(p.id as string, {
      name: (p.full_name as string) || 'Driver',
      phone: (p.phone as string) || '—',
    });
  }

  return (vehRes.data ?? []).map((v) => {
    const ownerId = (v.owner_user_id as string | null) ?? null;
    const owner = ownerId ? profMap.get(ownerId) : undefined;
    return {
      id: v.id as string,
      ownerUserId: ownerId,
      registrationNo: v.registration_no as string,
      vehicleName: v.vehicle_name as string,
      vehicleType: (v.vehicle_type as string) ?? 'Mini-Tempo',
      fuelType: (v.fuel_type as string) ?? 'Diesel',
      isActive: Boolean(v.is_active),
      ownerName: owner?.name ?? 'Driver-managed (unlinked)',
      ownerPhone: owner?.phone ?? '—',
    };
  });
}

export interface ActivityLogRow {
  id: string;
  userId: string;
  eventType: string;
  description: string;
  createdAt: string;
}

export async function fetchActivityLogs(): Promise<ActivityLogRow[]> {
  if (!supabase) return [];
  const { data, error } = await supabase
    .from('user_activity_logs')
    .select('id, user_id, event_type, description, created_at')
    .order('created_at', { ascending: false })
    .limit(100);
  if (error) throw error;
  return (data ?? []).map((r) => ({
    id: r.id as string,
    userId: r.user_id as string,
    eventType: r.event_type as string,
    description: r.description as string,
    createdAt: r.created_at as string,
  }));
}

// -----------------------------------------------------------------------------
// Support Tickets & Platform Announcements (Migration 00008)
// -----------------------------------------------------------------------------
export interface SupportTicketRow {
  id: string;
  userId: string;
  subject: string;
  message: string;
  status: 'open' | 'in_progress' | 'resolved' | 'closed';
  adminReply: string | null;
  createdAt: string;
}

export async function fetchSupportTickets(): Promise<SupportTicketRow[]> {
  if (!supabase) return [];
  const { data, error } = await supabase
    .from('support_tickets')
    .select('id, user_id, subject, message, status, admin_reply, created_at')
    .order('created_at', { ascending: false });
  if (error) throw error;
  return (data ?? []).map((r) => ({
    id: r.id as string,
    userId: r.user_id as string,
    subject: r.subject as string,
    message: r.message as string,
    status: r.status as SupportTicketRow['status'],
    adminReply: (r.admin_reply as string | null) ?? null,
    createdAt: r.created_at as string,
  }));
}

export async function updateSupportTicketStatus(
  id: string,
  status: SupportTicketRow['status'],
  adminReply?: string
) {
  if (!supabase) throw new Error('Supabase is not configured.');
  const { error } = await supabase
    .from('support_tickets')
    .update({ status, admin_reply: adminReply ?? null, updated_at: new Date().toISOString() })
    .eq('id', id);
  if (error) throw error;
}

export interface AnnouncementRow {
  id: string;
  title: string;
  body: string;
  audience: 'all' | 'drivers';
  isActive: boolean;
  createdAt: string;
}

export async function fetchAnnouncements(): Promise<AnnouncementRow[]> {
  if (!supabase) return [];
  const { data, error } = await supabase
    .from('platform_announcements')
    .select('id, title, body, audience, is_active, created_at')
    .order('created_at', { ascending: false });
  if (error) throw error;
  return (data ?? []).map((r) => ({
    id: r.id as string,
    title: r.title as string,
    body: r.body as string,
    audience: (r.audience as 'all' | 'drivers') ?? 'all',
    isActive: Boolean(r.is_active),
    createdAt: r.created_at as string,
  }));
}

export async function createAnnouncement(
  title: string,
  body: string,
  audience: 'all' | 'drivers' = 'drivers'
) {
  if (!supabase) throw new Error('Supabase is not configured.');
  const { data: userData } = await supabase.auth.getUser();
  const { error } = await supabase.from('platform_announcements').insert({
    title: title.trim(),
    body: body.trim(),
    audience,
    is_active: true,
    created_by: userData.user?.id ?? null,
  });
  if (error) throw error;
}
