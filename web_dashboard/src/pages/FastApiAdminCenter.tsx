import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  Activity,
  AlertTriangle,
  CheckCircle2,
  CreditCard,
  Download,
  Fuel,
  History,
  Info,
  RefreshCw,
  ShieldCheck,
  Truck,
  Users,
  Wallet,
  Wrench,
} from 'lucide-react';
import {
  Bar,
  BarChart,
  CartesianGrid,
  Cell,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from 'recharts';
import { apiRequest } from '../lib/apiClient';
import { useApp } from '../context/AppContext';
import { KpiCard } from '../components/ui/KpiCard';
import { EmptyState } from '../components/ui/EmptyState';
import { downloadCSV } from '../utils/exports';
import { formatINR } from '../utils/format';
import { DriverProfileView } from './DriverProfileView';

interface FullOverviewResponse {
  fetched_at: string;
  summary: Record<string, number | string | null>;
  drivers: Array<{
    id: string;
    full_name: string;
    phone: string | null;
    preferred_language: string;
    is_active: boolean;
    created_at: string;
    email: string | null;
    is_email_verified: boolean;
    password_reset_required: boolean;
    last_login_at: string | null;
    vehicle_count: number;
    trip_count: number;
    revenue_earned: number;
    payments_collected: number;
  }>;
  trips: Array<{
    id: string;
    trip_code: string;
    trip_date: string;
    trip_category: string;
    pickup_location_type: string;
    pickup_location_name: string | null;
    destination_location_type: string;
    destination_location_name: string | null;
    distance_km: number;
    total_revenue: number;
    status: string;
    driver_name: string;
  }>;
  payments: Array<{
    id: string;
    payment_date: string;
    amount: number;
    payment_method: string;
    reference_no: string | null;
    trip_code: string;
    driver_name: string;
  }>;
  fuel_records: Array<{
    id: string;
    purchase_date: string;
    fuel_station: string;
    litres: number;
    price_per_litre: number;
    total_amount: number;
    payment_method: string;
    driver_name: string;
  }>;
  expenses: Array<{
    id: string;
    expense_date: string;
    category: string;
    description: string;
    vendor: string | null;
    amount: number;
    payment_method: string;
    driver_name: string;
  }>;
  sessions: Array<{
    id: string;
    device_info: string | null;
    created_at: string;
    expires_at: string;
    email: string;
    user_name: string;
    platform_role: string;
  }>;
  audit_logs: Array<{
    id: string;
    event_type: string;
    event_status: string;
    metadata: Record<string, unknown>;
    created_at: string;
    email: string;
    user_name: string;
  }>;
}

type CenterTab = 'overview' | 'drivers' | 'trips' | 'finance' | 'sessions' | 'audit';

const num = (v: unknown) => Number(v ?? 0);

const fmtTime = (iso: string | null) =>
  iso ? new Date(iso).toLocaleString('en-IN', { dateStyle: 'medium', timeStyle: 'short' }) : '—';

export const FastApiAdminCenter: React.FC = () => {
  const { searchQuery, notify, theme } = useApp();
  const isDark = theme === 'dark';

  const [tab, setTab] = useState<CenterTab>('overview');
  const [startDate, setStartDate] = useState(() => `${new Date().getFullYear()}-01-01`);
  const [endDate, setEndDate] = useState(() => `${new Date().getFullYear()}-12-31`);
  const [autoRefresh, setAutoRefresh] = useState(true);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [data, setData] = useState<FullOverviewResponse | null>(null);

  const [pendingUser, setPendingUser] = useState<{ id: string; name: string; nextActive: boolean } | null>(null);
  const [selectedDriverId, setSelectedDriverId] = useState<string | null>(null);
  const [profileRefreshTick, setProfileRefreshTick] = useState(0);
  const [reason, setReason] = useState('');
  const [updating, setUpdating] = useState(false);

  const load = useCallback(async (silent = false) => {
    if (!silent) setLoading(true);
    setError(null);
    try {
      const res = await apiRequest<FullOverviewResponse>(
        `/api/v1/admin/full-overview?start_date=${encodeURIComponent(startDate)}&end_date=${encodeURIComponent(endDate)}`
      );
      setData(res);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to load live admin data.');
    } finally {
      if (!silent) setLoading(false);
    }
  }, [startDate, endDate]);

  useEffect(() => {
    void load();
  }, [load]);

  // Real-time 30s polling
  useEffect(() => {
    if (!autoRefresh) return;
    const id = window.setInterval(() => {
      void load(true);
    }, 30000);
    return () => window.clearInterval(id);
  }, [autoRefresh, load]);

  const confirmStatus = async () => {
    if (!pendingUser) return;
    setUpdating(true);
    try {
      await apiRequest(`/api/v1/admin/drivers/${pendingUser.id}/status`, {
        method: 'PATCH',
        body: JSON.stringify({ is_active: pendingUser.nextActive, reason: reason.trim() || null }),
      });
      notify(
        `${pendingUser.name} ${pendingUser.nextActive ? 'reactivated' : 'suspended (all JWT sessions revoked)'}.`,
        'success'
      );
      setPendingUser(null);
      setReason('');
      setProfileRefreshTick((v) => v + 1);
      await load();
    } catch (err) {
      notify(err instanceof Error ? err.message : 'Status update failed.', 'warning');
    } finally {
      setUpdating(false);
    }
  };

  const q = searchQuery.trim().toLowerCase();
  const s = data?.summary ?? {};

  const tripStatusChart = useMemo(
    () => [
      { name: 'Completed', value: num(s.completed_trips), color: '#10B981' },
      { name: 'Planned', value: num(s.planned_trips), color: '#3B82F6' },
      { name: 'In Progress', value: num(s.in_progress_trips), color: '#F59E0B' },
      { name: 'Cancelled', value: num(s.cancelled_trips), color: '#EF4444' },
    ],
    [s]
  );

  const filteredDrivers = (data?.drivers ?? []).filter(
    (d) =>
      !q ||
      d.full_name.toLowerCase().includes(q) ||
      (d.email ?? '').toLowerCase().includes(q) ||
      (d.phone ?? '').toLowerCase().includes(q)
  );
  const filteredTrips = (data?.trips ?? []).filter(
    (t) =>
      !q ||
      t.trip_code.toLowerCase().includes(q) ||
      t.driver_name.toLowerCase().includes(q) ||
      (t.pickup_location_name ?? '').toLowerCase().includes(q) ||
      (t.destination_location_name ?? '').toLowerCase().includes(q)
  );

  const tabs: Array<{ id: CenterTab; label: string; count?: number }> = [
    { id: 'overview', label: 'Overview' },
    { id: 'drivers', label: 'Drivers', count: data?.drivers.length },
    { id: 'trips', label: 'Trips', count: data?.trips.length },
    { id: 'finance', label: 'Finance', count: (data?.payments.length ?? 0) + (data?.expenses.length ?? 0) },
    { id: 'sessions', label: 'Live Sessions', count: data?.sessions.length },
    { id: 'audit', label: 'Auth Audit', count: data?.audit_logs.length },
  ];

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex flex-col gap-4 lg:flex-row lg:items-center lg:justify-between">
        <div>
          <h1 className="flex items-center gap-2 text-2xl font-extrabold tracking-tight text-ink-primary dark:text-white">
            <ShieldCheck className="h-6 w-6 text-brand-blue" />
            Main Admin Command Center
          </h1>
          <p className="mt-1 text-xs text-ink-secondary dark:text-slate-300">
            Live FastAPI JWT + PostgreSQL • Read-only on driver financial records
            {data?.fetched_at ? ` • Updated ${fmtTime(data.fetched_at)}` : ''}
          </p>
        </div>

        <div className="flex flex-wrap items-center gap-2">
          <input
            type="date"
            value={startDate}
            onChange={(e) => setStartDate(e.target.value)}
            className="rounded-xl border border-slate-200 bg-white px-2.5 py-1.5 text-xs font-medium text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-white"
          />
          <span className="text-xs text-slate-400">to</span>
          <input
            type="date"
            value={endDate}
            onChange={(e) => setEndDate(e.target.value)}
            className="rounded-xl border border-slate-200 bg-white px-2.5 py-1.5 text-xs font-medium text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-white"
          />
          <button
            type="button"
            onClick={() => setAutoRefresh((v) => !v)}
            className={`rounded-xl border px-3 py-1.5 text-xs font-semibold transition ${
              autoRefresh
                ? 'border-emerald-300 bg-emerald-50 text-emerald-700 dark:border-emerald-500/40 dark:bg-emerald-500/15 dark:text-emerald-300'
                : 'border-slate-200 bg-white text-ink-secondary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-300'
            }`}
          >
            {autoRefresh ? '● Live 30s' : 'Auto-Refresh Off'}
          </button>
          <button
            type="button"
            onClick={() => void load()}
            disabled={loading}
            className="inline-flex items-center gap-1.5 rounded-xl bg-brand-blue px-3.5 py-1.5 text-xs font-semibold text-white transition hover:opacity-95 disabled:opacity-60"
          >
            <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
            Refresh
          </button>
        </div>
      </div>

      {/* Clear Financial Transparency Banner */}
      <div className="flex items-start gap-2.5 rounded-2xl border border-cyan-200 bg-cyan-50/80 px-4 py-3 text-xs text-cyan-900 dark:border-cyan-500/30 dark:bg-cyan-500/10 dark:text-cyan-200">
        <Info className="mt-0.5 h-4 w-4 shrink-0" />
        <span>
          <strong>Driver-Reported Figures:</strong> Transportation revenue, payments, fuel, expenses, and profit shown here are
          aggregated from independent drivers’ records for platform monitoring — they are <strong>not</strong> TempoTrack company revenue.
        </span>
      </div>

      {error && (
        <div className="rounded-2xl border border-rose-200 bg-rose-50 px-4 py-3 text-xs font-medium text-rose-700 dark:border-rose-500/40 dark:bg-rose-500/15 dark:text-rose-200">
          {error}
        </div>
      )}

      {/* Tabs */}
      <div className="flex flex-wrap gap-2 border-b border-slate-200 pb-3 dark:border-navy-border">
        {tabs.map((item) => (
          <button
            key={item.id}
            type="button"
            onClick={() => setTab(item.id)}
            className={`rounded-xl px-3.5 py-2 text-xs font-semibold transition ${
              tab === item.id
                ? 'bg-brand-blue text-white shadow-sm'
                : 'bg-white text-ink-secondary hover:bg-slate-100 dark:bg-navy-surface dark:text-slate-300 dark:hover:bg-navy-border'
            }`}
          >
            {item.label}
            {item.count !== undefined ? ` (${item.count})` : ''}
          </button>
        ))}
      </div>

      {/* OVERVIEW */}
      {tab === 'overview' && (
        <div className="space-y-6">
          <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
            <KpiCard title="Total Drivers" value={String(num(s.total_drivers))} subtitle={`${num(s.active_drivers)} active • ${num(s.inactive_drivers)} suspended`} icon={Users} accent="blue" />
            <KpiCard title="Active JWT Sessions" value={String(num(s.active_sessions))} subtitle={`${num(s.unverified_users)} unverified email`} icon={Activity} accent="teal" />
            <KpiCard title="Total Trips" value={String(num(s.total_trips))} subtitle={`${num(s.completed_trips)} completed • ${num(s.total_distance_km).toFixed(0)} km`} icon={Truck} accent="cyan" />
            <KpiCard title="Total Expenses" value={formatINR(num(s.total_expenses))} subtitle={`Diesel: ${formatINR(num(s.diesel_purchases))}`} icon={Fuel} accent="amber" />
            <KpiCard title="Revenue Earned" value={formatINR(num(s.revenue_earned))} subtitle="Completed trips (driver-reported)" icon={Wallet} accent="emerald" />
            <KpiCard title="Payments Collected" value={formatINR(num(s.cash_collected))} subtitle="Actual recorded receipts" icon={CreditCard} accent="teal" />
            <KpiCard title="Outstanding Balance" value={formatINR(num(s.outstanding_payments))} subtitle="Completed − Valid payments" icon={AlertTriangle} accent="amber" />
            <KpiCard
              title="Operating Profit"
              value={formatINR(num(s.operating_profit))}
              subtitle={`Expenses: ${formatINR(num(s.total_expenses))}`}
              icon={ShieldCheck}
              accent={num(s.operating_profit) < 0 ? 'rose' : 'emerald'}
            />
          </div>

          <div className="grid gap-5 lg:grid-cols-3">
            <div className="rounded-3xl border border-slate-200 bg-white p-5 dark:border-navy-border dark:bg-navy-surface lg:col-span-2">
              <h3 className="text-sm font-bold text-ink-primary dark:text-white">Trip Status Distribution</h3>
              <p className="text-xs text-ink-secondary dark:text-slate-400">Filtered date range ({startDate} → {endDate})</p>
              <div className="mt-4 h-56">
                <ResponsiveContainer width="100%" height="100%">
                  <BarChart data={tripStatusChart}>
                    <CartesianGrid strokeDasharray="3 3" stroke={isDark ? '#1E2D45' : '#E2E8F0'} />
                    <XAxis dataKey="name" tick={{ fill: isDark ? '#CBD5E1' : '#475569', fontSize: 12 }} />
                    <YAxis allowDecimals={false} tick={{ fill: isDark ? '#CBD5E1' : '#475569', fontSize: 12 }} />
                    <Tooltip contentStyle={{ backgroundColor: isDark ? '#0B1220' : '#FFFFFF', borderRadius: 12 }} />
                    <Bar dataKey="value" radius={[8, 8, 0, 0]}>
                      {tripStatusChart.map((entry) => (
                        <Cell key={entry.name} fill={entry.color} />
                      ))}
                    </Bar>
                  </BarChart>
                </ResponsiveContainer>
              </div>
            </div>

            <div className="rounded-3xl border border-slate-200 bg-white p-5 dark:border-navy-border dark:bg-navy-surface">
              <h3 className="text-sm font-bold text-ink-primary dark:text-white">Expense Summary & Alerts</h3>
              <div className="mt-4 space-y-3 text-xs">
                <div className="flex items-center justify-between rounded-xl bg-slate-50 px-3 py-2.5 dark:bg-navy-deep">
                  <span className="flex items-center gap-2 text-ink-secondary dark:text-slate-300"><Fuel className="h-4 w-4 text-amber-500" />Diesel Purchases</span>
                  <span className="font-bold text-ink-primary dark:text-white">{formatINR(num(s.diesel_purchases))}</span>
                </div>
                <div className="flex items-center justify-between rounded-xl bg-slate-50 px-3 py-2.5 dark:bg-navy-deep">
                  <span className="flex items-center gap-2 text-ink-secondary dark:text-slate-300"><Wrench className="h-4 w-4 text-blue-500" />Maintenance</span>
                  <span className="font-bold text-ink-primary dark:text-white">{formatINR(num(s.maintenance_expenses))}</span>
                </div>
                <div className="flex items-center justify-between rounded-xl bg-slate-50 px-3 py-2.5 dark:bg-navy-deep">
                  <span className="text-ink-secondary dark:text-slate-300">Other Expenses</span>
                  <span className="font-bold text-ink-primary dark:text-white">{formatINR(num(s.other_expenses))}</span>
                </div>
                {num(s.unverified_users) > 0 && (
                  <div className="rounded-xl border border-amber-200 bg-amber-50 px-3 py-2 text-amber-800 dark:border-amber-500/40 dark:bg-amber-500/15 dark:text-amber-200">
                    {num(s.unverified_users)} account(s) pending email OTP verification.
                  </div>
                )}
                {num(s.inactive_drivers) > 0 && (
                  <div className="rounded-xl border border-rose-200 bg-rose-50 px-3 py-2 text-rose-800 dark:border-rose-500/40 dark:bg-rose-500/15 dark:text-rose-200">
                    {num(s.inactive_drivers)} suspended driver account(s).
                  </div>
                )}
              </div>
            </div>
          </div>
        </div>
      )}

      {/* DRIVERS */}
      {tab === 'drivers' && selectedDriverId && (
        <DriverProfileView
          driverId={selectedDriverId}
          refreshTick={profileRefreshTick}
          onBack={() => setSelectedDriverId(null)}
          onToggleStatus={(id, name, nextActive) => setPendingUser({ id, name, nextActive })}
        />
      )}
      {tab === 'drivers' && !selectedDriverId && (
        <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
          <div className="flex items-center justify-between border-b border-slate-200 px-5 py-3.5 dark:border-navy-border">
            <h3 className="text-sm font-bold text-ink-primary dark:text-white">Registered Drivers ({filteredDrivers.length})</h3>
            <button
              type="button"
              onClick={() =>
                downloadCSV(
                  'tempotrack-drivers.csv',
                  ['Name', 'Email', 'Phone', 'Verified', 'Active', 'Vehicles', 'Trips', 'Revenue', 'Collected', 'Last Login'],
                  filteredDrivers.map((d) => [d.full_name, d.email ?? '', d.phone ?? '', d.is_email_verified ? 'Yes' : 'No', d.is_active ? 'Active' : 'Suspended', d.vehicle_count, d.trip_count, d.revenue_earned, d.payments_collected, d.last_login_at ?? ''])
                )
              }
              className="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-semibold dark:border-slate-600"
            >
              <Download className="h-3.5 w-3.5" /> CSV
            </button>
          </div>
          {filteredDrivers.length === 0 ? (
            <EmptyState title="No matching drivers" description="Try adjusting your search query." />
          ) : (
            <div className="overflow-x-auto">
              <table className="min-w-full text-left text-xs">
                <thead className="bg-slate-50 text-ink-secondary dark:bg-navy-deep dark:text-slate-300">
                  <tr>
                    <th className="px-4 py-3 font-semibold">Driver</th>
                    <th className="px-4 py-3 font-semibold">Email / OTP</th>
                    <th className="px-4 py-3 font-semibold">Trips / Veh</th>
                    <th className="px-4 py-3 font-semibold">Revenue</th>
                    <th className="px-4 py-3 font-semibold">Collected</th>
                    <th className="px-4 py-3 font-semibold">Last Login</th>
                    <th className="px-4 py-3 font-semibold">Status</th>
                    <th className="px-4 py-3 font-semibold">Action</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                  {filteredDrivers.map((d) => (
                    <tr
                      key={d.id}
                      onClick={() => setSelectedDriverId(d.id)}
                      className="cursor-pointer transition hover:bg-blue-50/60 dark:hover:bg-navy-deep/70"
                    >
                      <td className="px-4 py-3">
                        <p className="font-bold text-brand-blue hover:underline dark:text-cyan-300">{d.full_name}</p>
                        <p className="text-[11px] text-slate-400">{d.phone || 'No phone'}</p>
                      </td>
                      <td className="px-4 py-3">
                        <p className="text-ink-primary dark:text-slate-200">{d.email || '—'}</p>
                        <span className={`inline-flex items-center gap-1 text-[10px] font-semibold ${d.is_email_verified ? 'text-emerald-600' : 'text-amber-600'}`}>
                          {d.is_email_verified ? <><CheckCircle2 className="h-3 w-3" /> Verified</> : 'Unverified'}
                        </span>
                      </td>
                      <td className="px-4 py-3 font-medium">{d.trip_count} / {d.vehicle_count}</td>
                      <td className="px-4 py-3 font-bold text-emerald-600 dark:text-emerald-400">{formatINR(num(d.revenue_earned))}</td>
                      <td className="px-4 py-3 font-medium">{formatINR(num(d.payments_collected))}</td>
                      <td className="px-4 py-3 text-slate-500 dark:text-slate-400">{fmtTime(d.last_login_at)}</td>
                      <td className="px-4 py-3">
                        <span className={`rounded-full px-2 py-0.5 text-[10px] font-bold ${d.is_active ? 'bg-emerald-100 text-emerald-700 dark:bg-emerald-500/20 dark:text-emerald-300' : 'bg-rose-100 text-rose-700 dark:bg-rose-500/20 dark:text-rose-300'}`}>
                          {d.is_active ? 'Active' : 'Suspended'}
                        </span>
                      </td>
                      <td className="px-4 py-3" onClick={(e) => e.stopPropagation()}>
                        <button
                          type="button"
                          onClick={() => setPendingUser({ id: d.id, name: d.full_name, nextActive: !d.is_active })}
                          className={`rounded-lg px-2.5 py-1 text-[11px] font-semibold ${d.is_active ? 'bg-rose-50 text-rose-700 hover:bg-rose-100 dark:bg-rose-500/20 dark:text-rose-300' : 'bg-emerald-50 text-emerald-700 hover:bg-emerald-100 dark:bg-emerald-500/20 dark:text-emerald-300'}`}
                        >
                          {d.is_active ? 'Suspend' : 'Reactivate'}
                        </button>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>
      )}

      {/* TRIPS */}
      {tab === 'trips' && (
        <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
          <div className="flex items-center justify-between border-b border-slate-200 px-5 py-3.5 dark:border-navy-border">
            <h3 className="text-sm font-bold text-ink-primary dark:text-white">All Platform Trips — Read-Only ({filteredTrips.length})</h3>
            <button
              type="button"
              onClick={() =>
                downloadCSV(
                  'tempotrack-trips.csv',
                  ['Code', 'Date', 'Driver', 'Category', 'Route', 'Distance (km)', 'Revenue', 'Status'],
                  filteredTrips.map((t) => [t.trip_code, t.trip_date, t.driver_name, t.trip_category, `${t.pickup_location_name ?? ''} -> ${t.destination_location_name ?? ''}`, t.distance_km, t.total_revenue, t.status])
                )
              }
              className="inline-flex items-center gap-1.5 rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-semibold dark:border-slate-600"
            >
              <Download className="h-3.5 w-3.5" /> CSV
            </button>
          </div>
          {filteredTrips.length === 0 ? (
            <EmptyState title="No trips found" description="No trips match the selected date range or search." />
          ) : (
            <div className="overflow-x-auto">
              <table className="min-w-full text-left text-xs">
                <thead className="bg-slate-50 text-ink-secondary dark:bg-navy-deep dark:text-slate-300">
                  <tr>
                    <th className="px-4 py-3 font-semibold">Trip</th>
                    <th className="px-4 py-3 font-semibold">Driver</th>
                    <th className="px-4 py-3 font-semibold">Route & Type</th>
                    <th className="px-4 py-3 font-semibold">Distance</th>
                    <th className="px-4 py-3 font-semibold">Revenue</th>
                    <th className="px-4 py-3 font-semibold">Status</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                  {filteredTrips.map((t) => (
                    <tr key={t.id}>
                      <td className="px-4 py-3"><p className="font-bold">{t.trip_code}</p><p className="text-[11px] text-slate-400">{t.trip_date}</p></td>
                      <td className="px-4 py-3 font-medium">{t.driver_name}</td>
                      <td className="px-4 py-3">
                        <p className="text-[10px] font-bold uppercase text-brand-blue dark:text-cyan-300">{t.pickup_location_type} → {t.destination_location_type} • {t.trip_category}</p>
                        <p className="font-medium">{t.pickup_location_name || '—'} → {t.destination_location_name || '—'}</p>
                      </td>
                      <td className="px-4 py-3">{num(t.distance_km).toFixed(1)} km</td>
                      <td className="px-4 py-3 font-bold text-emerald-600 dark:text-emerald-400">{formatINR(num(t.total_revenue))}</td>
                      <td className="px-4 py-3 font-semibold">{t.status}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>
      )}

      {/* FINANCE */}
      {tab === 'finance' && (
        <div className="space-y-5">
          <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
            <div className="border-b border-slate-200 px-5 py-3.5 text-sm font-bold dark:border-navy-border">Payments ({data?.payments.length ?? 0})</div>
            {(data?.payments.length ?? 0) === 0 ? (
              <EmptyState title="No payments recorded" description="No payments in this date range." />
            ) : (
              <div className="overflow-x-auto">
                <table className="min-w-full text-left text-xs">
                  <thead className="bg-slate-50 dark:bg-navy-deep"><tr><th className="px-4 py-2.5">Date</th><th className="px-4 py-2.5">Trip</th><th className="px-4 py-2.5">Driver</th><th className="px-4 py-2.5">Method</th><th className="px-4 py-2.5">Amount</th></tr></thead>
                  <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                    {data?.payments.map((p) => (
                      <tr key={p.id}><td className="px-4 py-2.5">{p.payment_date}</td><td className="px-4 py-2.5 font-semibold">{p.trip_code}</td><td className="px-4 py-2.5">{p.driver_name}</td><td className="px-4 py-2.5">{p.payment_method}</td><td className="px-4 py-2.5 font-bold text-teal-600 dark:text-teal-300">{formatINR(num(p.amount))}</td></tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </div>
          <div className="grid gap-5 lg:grid-cols-2">
            <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
              <div className="border-b border-slate-200 px-5 py-3.5 text-sm font-bold dark:border-navy-border">Fuel Purchases ({data?.fuel_records.length ?? 0})</div>
              <div className="divide-y divide-slate-100 text-xs dark:divide-navy-border">
                {(data?.fuel_records ?? []).map((f) => (
                  <div key={f.id} className="flex items-center justify-between px-4 py-2.5">
                    <div><p className="font-semibold">{f.fuel_station} ({num(f.litres).toFixed(1)} L)</p><p className="text-[11px] text-slate-400">{f.driver_name} • {f.purchase_date}</p></div>
                    <span className="font-bold text-amber-600">{formatINR(num(f.total_amount))}</span>
                  </div>
                ))}
              </div>
            </div>
            <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
              <div className="border-b border-slate-200 px-5 py-3.5 text-sm font-bold dark:border-navy-border">Expenses ({data?.expenses.length ?? 0})</div>
              <div className="divide-y divide-slate-100 text-xs dark:divide-navy-border">
                {(data?.expenses ?? []).map((e) => (
                  <div key={e.id} className="flex items-center justify-between px-4 py-2.5">
                    <div><p className="font-semibold">{e.category} — {e.description}</p><p className="text-[11px] text-slate-400">{e.driver_name} • {e.expense_date}</p></div>
                    <span className="font-bold text-rose-600">{formatINR(num(e.amount))}</span>
                  </div>
                ))}
              </div>
            </div>
          </div>
        </div>
      )}

      {/* LIVE SESSIONS */}
      {tab === 'sessions' && (
        <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
          <div className="border-b border-slate-200 px-5 py-3.5 text-sm font-bold dark:border-navy-border">Active JWT Device Sessions ({data?.sessions.length ?? 0})</div>
          {(data?.sessions.length ?? 0) === 0 ? (
            <EmptyState title="No active JWT sessions" description="Sessions appear here after users sign in via FastAPI JWT." />
          ) : (
            <div className="divide-y divide-slate-100 text-xs dark:divide-navy-border">
              {data?.sessions.map((sess) => (
                <div key={sess.id} className="flex flex-wrap items-center justify-between gap-2 px-5 py-3">
                  <div>
                    <p className="font-bold">{sess.user_name} <span className="font-normal text-slate-400">({sess.email})</span></p>
                    <p className="text-[11px] text-slate-400">{sess.device_info || 'Unknown device'} • Role: {sess.platform_role}</p>
                  </div>
                  <div className="text-right text-[11px] text-slate-400">
                    <p>Started: {fmtTime(sess.created_at)}</p>
                    <p>Expires: {fmtTime(sess.expires_at)}</p>
                  </div>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* AUTH AUDIT */}
      {tab === 'audit' && (
        <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
          <div className="flex items-center justify-between border-b border-slate-200 px-5 py-3.5 dark:border-navy-border">
            <h3 className="flex items-center gap-2 text-sm font-bold"><History className="h-4 w-4 text-brand-blue" />Immutable Auth Audit Logs ({data?.audit_logs.length ?? 0})</h3>
          </div>
          {(data?.audit_logs.length ?? 0) === 0 ? (
            <EmptyState title="No audit events yet" description="Login, OTP, registration, password reset & suspension events appear here." />
          ) : (
            <div className="divide-y divide-slate-100 text-xs dark:divide-navy-border">
              {data?.audit_logs.map((log) => (
                <div key={log.id} className="flex flex-wrap items-center justify-between gap-2 px-5 py-3">
                  <div>
                    <p className="font-bold">{log.event_type} <span className="text-[10px] font-semibold uppercase text-slate-400">({log.event_status})</span></p>
                    <p className="text-[11px] text-slate-400">{log.user_name} ({log.email})</p>
                  </div>
                  <span className="text-[11px] text-slate-400">{fmtTime(log.created_at)}</span>
                </div>
              ))}
            </div>
          )}
        </div>
      )}

      {/* Suspend / Reactivate Confirmation Modal */}
      {pendingUser && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4">
          <div className="w-full max-w-md rounded-2xl border border-slate-200 bg-white p-6 shadow-xl dark:border-navy-border dark:bg-navy-surface">
            <h3 className="text-lg font-bold text-ink-primary dark:text-white">
              {pendingUser.nextActive ? 'Reactivate Driver?' : 'Suspend Driver Account?'}
            </h3>
            <p className="mt-2 text-xs text-ink-secondary dark:text-slate-300">
              {pendingUser.nextActive
                ? `${pendingUser.name} will regain full access to their existing records.`
                : `${pendingUser.name} will be immediately logged out of all active JWT sessions. All historical trips & payments remain permanently preserved.`}
            </p>
            <textarea
              value={reason}
              onChange={(e) => setReason(e.target.value)}
              placeholder="Optional audit reason..."
              rows={2}
              className="mt-3 w-full rounded-xl border border-slate-200 bg-slate-50 p-2.5 text-xs dark:border-slate-600 dark:bg-navy-deep dark:text-white"
            />
            <div className="mt-4 flex justify-end gap-2">
              <button
                type="button"
                onClick={() => { setPendingUser(null); setReason(''); }}
                className="rounded-xl border border-slate-200 px-3.5 py-2 text-xs font-semibold dark:border-slate-600"
              >
                Cancel
              </button>
              <button
                type="button"
                disabled={updating}
                onClick={() => void confirmStatus()}
                className={`rounded-xl px-4 py-2 text-xs font-semibold text-white ${pendingUser.nextActive ? 'bg-emerald-600' : 'bg-rose-600'}`}
              >
                {updating ? 'Updating...' : pendingUser.nextActive ? 'Reactivate' : 'Suspend Now'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
