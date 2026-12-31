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
  Sparkles,
  TrendingUp,
  Truck,
  Users,
  Wallet,
  Wrench,
} from 'lucide-react';
import {
  Area,
  AreaChart,
  Bar,
  BarChart,
  CartesianGrid,
  Cell,
  Legend,
  Pie,
  PieChart,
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
  const { searchQuery, notify, theme, userName } = useApp();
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
  const [trendMode, setTrendMode] = useState<'auto' | 'daily' | 'monthly'>('auto');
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

  const tripStatusNonZero = useMemo(
    () => tripStatusChart.filter((d) => d.value > 0),
    [tripStatusChart]
  );

  const expenseMixChart = useMemo(
    () =>
      [
        { name: 'Diesel', value: num(s.diesel_purchases), color: '#F59E0B' },
        { name: 'Maintenance', value: num(s.maintenance_expenses), color: '#6366F1' },
        { name: 'Other', value: num(s.other_expenses), color: '#EC4899' },
      ].filter((d) => d.value > 0),
    [s]
  );

  const monthlyTrendData = useMemo(() => {
    const map = new Map<string, { label: string; revenue: number; collected: number; expenses: number }>();
    const ensure = (iso: string) => {
      const key = (iso || '').slice(0, 7);
      if (!key) return null;
      if (!map.has(key)) {
        const [y, m] = key.split('-');
        const label = new Date(Number(y), Number(m) - 1, 1).toLocaleString('en-IN', {
          month: 'short',
          year: 'numeric',
        });
        map.set(key, { label, revenue: 0, collected: 0, expenses: 0 });
      }
      return map.get(key)!;
    };

    for (const t of data?.trips ?? []) {
      if (t.status === 'Cancelled') continue;
      const bucket = ensure(t.trip_date);
      if (bucket) bucket.revenue += num(t.total_revenue);
    }
    for (const p of data?.payments ?? []) {
      const bucket = ensure(p.payment_date);
      if (bucket) bucket.collected += num(p.amount);
    }
    for (const f of data?.fuel_records ?? []) {
      const bucket = ensure(f.purchase_date);
      if (bucket) bucket.expenses += num(f.total_amount);
    }
    for (const e of data?.expenses ?? []) {
      const bucket = ensure(e.expense_date);
      if (bucket) bucket.expenses += num(e.amount);
    }

    return Array.from(map.entries())
      .sort(([a], [b]) => a.localeCompare(b))
      .map(([, val]) => val);
  }, [data]);

  const dailyTrendData = useMemo(() => {
    const map = new Map<string, { label: string; revenue: number; collected: number; expenses: number }>();
    const ensure = (iso: string) => {
      const key = (iso || '').slice(0, 10);
      if (!key) return null;
      if (!map.has(key)) {
        const [y, m, d] = key.split('-');
        const label = new Date(Number(y), Number(m) - 1, Number(d)).toLocaleString('en-IN', {
          day: '2-digit',
          month: 'short',
        });
        map.set(key, { label, revenue: 0, collected: 0, expenses: 0 });
      }
      return map.get(key)!;
    };

    for (const t of data?.trips ?? []) {
      if (t.status === 'Cancelled') continue;
      const bucket = ensure(t.trip_date);
      if (bucket) bucket.revenue += num(t.total_revenue);
    }
    for (const p of data?.payments ?? []) {
      const bucket = ensure(p.payment_date);
      if (bucket) bucket.collected += num(p.amount);
    }
    for (const f of data?.fuel_records ?? []) {
      const bucket = ensure(f.purchase_date);
      if (bucket) bucket.expenses += num(f.total_amount);
    }
    for (const e of data?.expenses ?? []) {
      const bucket = ensure(e.expense_date);
      if (bucket) bucket.expenses += num(e.amount);
    }

    return Array.from(map.entries())
      .sort(([a], [b]) => a.localeCompare(b))
      .map(([, val]) => val);
  }, [data]);

  const activeTrendView: 'daily' | 'monthly' =
    trendMode === 'auto' ? (monthlyTrendData.length <= 1 ? 'daily' : 'monthly') : trendMode;
  const activeTrendData = activeTrendView === 'daily' ? dailyTrendData : monthlyTrendData;

  const driverLeaderboard = useMemo(
    () =>
      (data?.drivers ?? [])
        .slice(0, 6)
        .map((d) => ({
          name: d.full_name.split(' ')[0] || d.full_name,
          revenue: num(d.revenue_earned),
          collected: num(d.payments_collected),
          trips: num(d.trip_count),
        }))
        .sort((a, b) => b.revenue - a.revenue),
    [data]
  );

  const categoryChart = useMemo(() => {
    const counts = new Map<string, number>();
    for (const t of data?.trips ?? []) {
      const cat = (t.trip_category || 'Other').replace(' Transport', '');
      counts.set(cat, (counts.get(cat) ?? 0) + 1);
    }
    const palette = ['#2563EB', '#06B6D4', '#8B5CF6', '#10B981', '#F59E0B', '#EC4899'];
    return Array.from(counts.entries())
      .map(([name, trips], idx) => ({
        name,
        trips,
        color: palette[idx % palette.length],
      }))
      .sort((a, b) => b.trips - a.trips);
  }, [data]);

  const collectionRate = num(s.revenue_earned) > 0
    ? Math.min(100, Math.round((num(s.cash_collected) / num(s.revenue_earned)) * 100))
    : 0;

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
          {/* Vibrant Animated Hero Banner */}
          <div className="tt-fade-up relative overflow-hidden rounded-3xl bg-gradient-to-br from-[#071a3d] via-[#133b8a] to-[#0ea5e9] p-6 text-white shadow-xl">
            {/* Decorative floating shapes */}
            <div className="tt-float pointer-events-none absolute -right-12 -top-12 h-52 w-52 rounded-full bg-cyan-300/20 blur-2xl" />
            <div className="tt-float-delayed pointer-events-none absolute bottom-0 left-1/3 h-40 w-40 rounded-full bg-emerald-400/20 blur-2xl" />
            <div className="tt-float pointer-events-none absolute right-24 top-8 h-12 w-12 rotate-45 rounded-xl border border-white/20 bg-white/10" />
            <div className="tt-float-delayed pointer-events-none absolute bottom-6 right-10 h-8 w-8 rounded-full border border-cyan-200/35 bg-cyan-200/15" />

            <div className="relative z-10 flex flex-col gap-5 lg:flex-row lg:items-center lg:justify-between">
              <div>
                <div className="inline-flex items-center gap-1.5 rounded-full bg-white/15 px-3 py-1 text-[11px] font-semibold text-cyan-100 backdrop-blur-sm">
                  <Sparkles className="h-3.5 w-3.5 text-amber-300" />
                  Live Fleet Analytics • {startDate} → {endDate}
                </div>
                <h2 className="mt-3 text-2xl font-black tracking-tight sm:text-3xl">
                  <span className="tt-shimmer-text">
                    Welcome back, {userName || 'Harish R'} (Admin)!
                  </span>{' '}
                  <span className="tt-wave">👋</span>
                </h2>
                <p className="mt-1 text-xs text-cyan-100/85 sm:text-sm">
                  {num(s.total_drivers)} drivers • {num(s.total_trips)} trips logged • {num(s.total_distance_km).toFixed(0)} km covered
                </p>
              </div>

              <div className="w-full max-w-xs rounded-2xl border border-white/20 bg-white/10 p-4 backdrop-blur-md">
                <div className="flex items-center justify-between text-xs font-semibold text-cyan-100">
                  <span className="flex items-center gap-1.5">
                    <TrendingUp className="h-4 w-4 text-emerald-300" />
                    Payment Collection Rate
                  </span>
                  <span className="text-base font-black text-white">{collectionRate}%</span>
                </div>
                <div className="mt-2.5 h-2.5 w-full overflow-hidden rounded-full bg-white/20">
                  <div
                    className="h-full rounded-full bg-gradient-to-r from-emerald-300 via-cyan-300 to-amber-300 transition-all duration-700"
                    style={{ width: `${collectionRate}%` }}
                  />
                </div>
                <p className="mt-2 text-[11px] text-cyan-100/80">
                  {formatINR(num(s.cash_collected))} collected of {formatINR(num(s.revenue_earned))} earned
                </p>
              </div>
            </div>
          </div>

          {/* Colorful Interactive KPI Grid */}
          <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
            <div className="tt-card-interactive tt-fade-up rounded-3xl" style={{ animationDelay: '0.05s' }}>
              <KpiCard title="Total Drivers" value={String(num(s.total_drivers))} subtitle={`${num(s.active_drivers)} active • ${num(s.inactive_drivers)} suspended`} icon={Users} accent="blue" />
            </div>
            <div className="tt-card-interactive tt-fade-up rounded-3xl" style={{ animationDelay: '0.1s' }}>
              <KpiCard title="Active JWT Sessions" value={String(num(s.active_sessions))} subtitle={`${num(s.unverified_users)} unverified email`} icon={Activity} accent="teal" />
            </div>
            <div className="tt-card-interactive tt-fade-up rounded-3xl" style={{ animationDelay: '0.15s' }}>
              <KpiCard title="Total Trips" value={String(num(s.total_trips))} subtitle={`${num(s.completed_trips)} completed • ${num(s.total_distance_km).toFixed(0)} km`} icon={Truck} accent="cyan" />
            </div>
            <div className="tt-card-interactive tt-fade-up rounded-3xl" style={{ animationDelay: '0.2s' }}>
              <KpiCard title="Total Expenses" value={formatINR(num(s.total_expenses))} subtitle={`Diesel: ${formatINR(num(s.diesel_purchases))}`} icon={Fuel} accent="amber" />
            </div>
            <div className="tt-card-interactive tt-fade-up rounded-3xl" style={{ animationDelay: '0.25s' }}>
              <KpiCard title="Revenue Earned" value={formatINR(num(s.revenue_earned))} subtitle="Completed trips (driver-reported)" icon={Wallet} accent="emerald" />
            </div>
            <div className="tt-card-interactive tt-fade-up rounded-3xl" style={{ animationDelay: '0.3s' }}>
              <KpiCard title="Payments Collected" value={formatINR(num(s.cash_collected))} subtitle="Actual recorded receipts" icon={CreditCard} accent="teal" />
            </div>
            <div className="tt-card-interactive tt-fade-up rounded-3xl" style={{ animationDelay: '0.35s' }}>
              <KpiCard title="Outstanding Balance" value={formatINR(num(s.outstanding_payments))} subtitle="Completed − Valid payments" icon={AlertTriangle} accent="amber" />
            </div>
            <div className="tt-card-interactive tt-fade-up rounded-3xl" style={{ animationDelay: '0.4s' }}>
              <KpiCard
                title="Operating Profit"
                value={formatINR(num(s.operating_profit))}
                subtitle={`Expenses: ${formatINR(num(s.total_expenses))}`}
                icon={ShieldCheck}
                accent={num(s.operating_profit) < 0 ? 'rose' : 'emerald'}
              />
            </div>
          </div>

          {/* Row 1 Charts: Monthly Financial Trend + Trip Status Donut */}
          <div className="grid gap-5 lg:grid-cols-3">
            <div className="tt-card-interactive rounded-3xl border border-slate-200 bg-white p-5 shadow-soft dark:border-navy-border dark:bg-navy-surface lg:col-span-2">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <div>
                  <h3 className="text-sm font-bold text-ink-primary dark:text-white">
                    {activeTrendView === 'daily' ? 'Daily' : 'Monthly'} Revenue, Collections & Expenses
                  </h3>
                  <p className="text-xs text-ink-secondary dark:text-slate-400">
                    Interactive live trend from PostgreSQL records ({activeTrendData.length} {activeTrendView === 'daily' ? 'day(s)' : 'month(s)'})
                  </p>
                </div>
                <div className="inline-flex rounded-xl border border-slate-200 bg-slate-50 p-0.5 text-[11px] font-bold dark:border-slate-700 dark:bg-navy-deep">
                  <button
                    type="button"
                    onClick={() => setTrendMode('daily')}
                    className={`rounded-lg px-2.5 py-1 transition ${
                      activeTrendView === 'daily'
                        ? 'bg-brand-blue text-white'
                        : 'text-ink-secondary hover:text-ink-primary dark:text-slate-300'
                    }`}
                  >
                    Daily
                  </button>
                  <button
                    type="button"
                    onClick={() => setTrendMode('monthly')}
                    className={`rounded-lg px-2.5 py-1 transition ${
                      activeTrendView === 'monthly'
                        ? 'bg-brand-blue text-white'
                        : 'text-ink-secondary hover:text-ink-primary dark:text-slate-300'
                    }`}
                  >
                    Monthly
                  </button>
                </div>
              </div>
              <div className="mt-4 h-64">
                {activeTrendData.length === 0 ? (
                  <EmptyState title="No trend data yet" description="Trips, payments, and expenses will appear here automatically." />
                ) : (
                  <ResponsiveContainer width="100%" height="100%">
                    <AreaChart data={activeTrendData}>
                      <defs>
                        <linearGradient id="revGrad" x1="0" y1="0" x2="0" y2="1">
                          <stop offset="5%" stopColor="#10B981" stopOpacity={0.45} />
                          <stop offset="95%" stopColor="#10B981" stopOpacity={0.0} />
                        </linearGradient>
                        <linearGradient id="colGrad" x1="0" y1="0" x2="0" y2="1">
                          <stop offset="5%" stopColor="#06B6D4" stopOpacity={0.4} />
                          <stop offset="95%" stopColor="#06B6D4" stopOpacity={0.0} />
                        </linearGradient>
                        <linearGradient id="expGrad" x1="0" y1="0" x2="0" y2="1">
                          <stop offset="5%" stopColor="#F59E0B" stopOpacity={0.35} />
                          <stop offset="95%" stopColor="#F59E0B" stopOpacity={0.0} />
                        </linearGradient>
                      </defs>
                      <CartesianGrid strokeDasharray="3 3" stroke={isDark ? '#1E2D45' : '#E2E8F0'} />
                      <XAxis dataKey="label" tick={{ fill: isDark ? '#CBD5E1' : '#475569', fontSize: 11 }} />
                      <YAxis tick={{ fill: isDark ? '#CBD5E1' : '#475569', fontSize: 11 }} />
                      <Tooltip
                        formatter={(value: number) => formatINR(value)}
                        contentStyle={{
                          backgroundColor: isDark ? '#0B1220' : '#FFFFFF',
                          borderColor: isDark ? '#334155' : '#E2E8F0',
                          color: isDark ? '#F8FAFC' : '#0F172A',
                          borderRadius: 12,
                          fontSize: 12,
                        }}
                        itemStyle={{ color: isDark ? '#F8FAFC' : '#0F172A', fontWeight: 600 }}
                        labelStyle={{ color: isDark ? '#93C5FD' : '#1E3A8A', fontWeight: 700 }}
                      />
                      <Legend wrapperStyle={{ fontSize: 11 }} />
                      <Area type="monotone" dataKey="revenue" name="Revenue" stroke="#10B981" strokeWidth={2.5} fill="url(#revGrad)" />
                      <Area type="monotone" dataKey="collected" name="Collected" stroke="#06B6D4" strokeWidth={2.5} fill="url(#colGrad)" />
                      <Area type="monotone" dataKey="expenses" name="Expenses" stroke="#F59E0B" strokeWidth={2} fill="url(#expGrad)" />
                    </AreaChart>
                  </ResponsiveContainer>
                )}
              </div>
            </div>

            <div className="tt-card-interactive rounded-3xl border border-slate-200 bg-white p-5 shadow-soft dark:border-navy-border dark:bg-navy-surface">
              <div className="flex items-center justify-between">
                <div>
                  <h3 className="text-sm font-bold text-ink-primary dark:text-white">Trip Status Share</h3>
                  <p className="text-xs text-ink-secondary dark:text-slate-400">Live status breakdown</p>
                </div>
                <span className="rounded-full bg-emerald-50 px-2.5 py-1 text-[10px] font-bold text-emerald-700 dark:bg-emerald-500/15 dark:text-emerald-300">
                  Donut
                </span>
              </div>
              <div className="mt-3 h-52">
                {tripStatusNonZero.length === 0 ? (
                  <EmptyState title="No trips yet" description="Create trips to see status breakdown." />
                ) : (
                  <ResponsiveContainer width="100%" height="100%">
                    <PieChart>
                      <Pie
                        data={tripStatusNonZero}
                        dataKey="value"
                        nameKey="name"
                        cx="50%"
                        cy="50%"
                        innerRadius={48}
                        outerRadius={78}
                        paddingAngle={4}
                        cornerRadius={6}
                      >
                        {tripStatusNonZero.map((entry) => (
                          <Cell key={entry.name} fill={entry.color} />
                        ))}
                      </Pie>
                      <Tooltip
                        contentStyle={{
                          backgroundColor: isDark ? '#0B1220' : '#FFFFFF',
                          borderColor: isDark ? '#334155' : '#E2E8F0',
                          color: isDark ? '#F8FAFC' : '#0F172A',
                          borderRadius: 12,
                          fontSize: 12,
                        }}
                        itemStyle={{ color: isDark ? '#F8FAFC' : '#0F172A', fontWeight: 600 }}
                        labelStyle={{ color: isDark ? '#93C5FD' : '#1E3A8A', fontWeight: 700 }}
                      />
                    </PieChart>
                  </ResponsiveContainer>
                )}
              </div>
              <div className="mt-1 grid grid-cols-2 gap-2 text-[11px]">
                {tripStatusChart.map((item) => (
                  <div key={item.name} className="flex items-center justify-between rounded-xl bg-slate-50 px-2.5 py-1.5 dark:bg-navy-deep">
                    <span className="flex items-center gap-1.5 font-medium text-ink-secondary dark:text-slate-300">
                      <span className="h-2.5 w-2.5 rounded-full" style={{ backgroundColor: item.color }} />
                      {item.name}
                    </span>
                    <span className="font-bold text-ink-primary dark:text-white">{item.value}</span>
                  </div>
                ))}
              </div>
            </div>
          </div>

          {/* Row 2 Charts: Driver Leaderboard + Expense Donut + Categories */}
          <div className="grid gap-5 lg:grid-cols-3">
            <div className="tt-card-interactive rounded-3xl border border-slate-200 bg-white p-5 shadow-soft dark:border-navy-border dark:bg-navy-surface">
              <h3 className="text-sm font-bold text-ink-primary dark:text-white">Driver Leaderboard</h3>
              <p className="text-xs text-ink-secondary dark:text-slate-400">Revenue vs Collected per driver</p>
              <div className="mt-4 h-56">
                {driverLeaderboard.length === 0 ? (
                  <EmptyState title="No drivers yet" description="Registered drivers appear here." />
                ) : (
                  <ResponsiveContainer width="100%" height="100%">
                    <BarChart data={driverLeaderboard}>
                      <CartesianGrid strokeDasharray="3 3" stroke={isDark ? '#1E2D45' : '#E2E8F0'} />
                      <XAxis dataKey="name" tick={{ fill: isDark ? '#CBD5E1' : '#475569', fontSize: 11 }} />
                      <YAxis tick={{ fill: isDark ? '#CBD5E1' : '#475569', fontSize: 11 }} />
                      <Tooltip
                        formatter={(value: number) => formatINR(value)}
                        contentStyle={{
                          backgroundColor: isDark ? '#0B1220' : '#FFFFFF',
                          borderColor: isDark ? '#334155' : '#E2E8F0',
                          color: isDark ? '#F8FAFC' : '#0F172A',
                          borderRadius: 12,
                          fontSize: 12,
                        }}
                        itemStyle={{ color: isDark ? '#F8FAFC' : '#0F172A', fontWeight: 600 }}
                        labelStyle={{ color: isDark ? '#93C5FD' : '#1E3A8A', fontWeight: 700 }}
                      />
                      <Legend wrapperStyle={{ fontSize: 11 }} />
                      <Bar dataKey="revenue" name="Revenue" fill="#3B82F6" radius={[6, 6, 0, 0]} />
                      <Bar dataKey="collected" name="Collected" fill="#10B981" radius={[6, 6, 0, 0]} />
                    </BarChart>
                  </ResponsiveContainer>
                )}
              </div>
            </div>

            <div className="tt-card-interactive rounded-3xl border border-slate-200 bg-white p-5 shadow-soft dark:border-navy-border dark:bg-navy-surface">
              <h3 className="text-sm font-bold text-ink-primary dark:text-white">Expense Mix</h3>
              <p className="text-xs text-ink-secondary dark:text-slate-400">Diesel, Maintenance & Other</p>
              <div className="mt-3 h-44">
                {expenseMixChart.length === 0 ? (
                  <EmptyState title="No expenses logged" description="Fuel & expense entries appear here." />
                ) : (
                  <ResponsiveContainer width="100%" height="100%">
                    <PieChart>
                      <Pie
                        data={expenseMixChart}
                        dataKey="value"
                        nameKey="name"
                        cx="50%"
                        cy="50%"
                        innerRadius={38}
                        outerRadius={68}
                        paddingAngle={4}
                        cornerRadius={6}
                      >
                        {expenseMixChart.map((entry) => (
                          <Cell key={entry.name} fill={entry.color} />
                        ))}
                      </Pie>
                      <Tooltip
                        formatter={(value: number) => formatINR(value)}
                        contentStyle={{
                          backgroundColor: isDark ? '#0B1220' : '#FFFFFF',
                          borderColor: isDark ? '#334155' : '#E2E8F0',
                          color: isDark ? '#F8FAFC' : '#0F172A',
                          borderRadius: 12,
                          fontSize: 12,
                        }}
                        itemStyle={{ color: isDark ? '#F8FAFC' : '#0F172A', fontWeight: 600 }}
                        labelStyle={{ color: isDark ? '#93C5FD' : '#1E3A8A', fontWeight: 700 }}
                      />
                    </PieChart>
                  </ResponsiveContainer>
                )}
              </div>
              <div className="mt-2 space-y-1.5 text-xs">
                <div className="flex items-center justify-between rounded-xl bg-amber-50 px-3 py-1.5 dark:bg-amber-500/10">
                  <span className="flex items-center gap-1.5 font-medium text-amber-800 dark:text-amber-300"><Fuel className="h-3.5 w-3.5" />Diesel</span>
                  <span className="font-bold text-ink-primary dark:text-white">{formatINR(num(s.diesel_purchases))}</span>
                </div>
                <div className="flex items-center justify-between rounded-xl bg-indigo-50 px-3 py-1.5 dark:bg-indigo-500/10">
                  <span className="flex items-center gap-1.5 font-medium text-indigo-800 dark:text-indigo-300"><Wrench className="h-3.5 w-3.5" />Maintenance</span>
                  <span className="font-bold text-ink-primary dark:text-white">{formatINR(num(s.maintenance_expenses))}</span>
                </div>
                <div className="flex items-center justify-between rounded-xl bg-pink-50 px-3 py-1.5 dark:bg-pink-500/10">
                  <span className="font-medium text-pink-800 dark:text-pink-300">Other</span>
                  <span className="font-bold text-ink-primary dark:text-white">{formatINR(num(s.other_expenses))}</span>
                </div>
              </div>
            </div>

            <div className="tt-card-interactive rounded-3xl border border-slate-200 bg-white p-5 shadow-soft dark:border-navy-border dark:bg-navy-surface">
              <h3 className="text-sm font-bold text-ink-primary dark:text-white">Trip Categories</h3>
              <p className="text-xs text-ink-secondary dark:text-slate-400">Most common goods transport types</p>
              <div className="mt-4 h-56">
                {categoryChart.length === 0 ? (
                  <EmptyState title="No categories yet" description="Trips grouped by category appear here." />
                ) : (
                  <ResponsiveContainer width="100%" height="100%">
                    <BarChart data={categoryChart} layout="vertical" margin={{ left: 10 }}>
                      <CartesianGrid strokeDasharray="3 3" stroke={isDark ? '#1E2D45' : '#E2E8F0'} />
                      <XAxis type="number" allowDecimals={false} tick={{ fill: isDark ? '#CBD5E1' : '#475569', fontSize: 11 }} />
                      <YAxis
                        type="category"
                        dataKey="name"
                        width={96}
                        tick={{ fill: isDark ? '#CBD5E1' : '#475569', fontSize: 10 }}
                      />
                      <Tooltip
                        contentStyle={{
                          backgroundColor: isDark ? '#0B1220' : '#FFFFFF',
                          borderColor: isDark ? '#334155' : '#E2E8F0',
                          color: isDark ? '#F8FAFC' : '#0F172A',
                          borderRadius: 12,
                          fontSize: 12,
                        }}
                        itemStyle={{ color: isDark ? '#F8FAFC' : '#0F172A', fontWeight: 600 }}
                        labelStyle={{ color: isDark ? '#93C5FD' : '#1E3A8A', fontWeight: 700 }}
                      />
                      <Bar dataKey="trips" name="Trips" radius={[0, 8, 8, 0]}>
                        {categoryChart.map((entry) => (
                          <Cell key={entry.name} fill={entry.color} />
                        ))}
                      </Bar>
                    </BarChart>
                  </ResponsiveContainer>
                )}
              </div>
            </div>
          </div>

          {/* Alerts Strip */}
          {(num(s.unverified_users) > 0 || num(s.inactive_drivers) > 0) && (
            <div className="grid gap-3 sm:grid-cols-2">
              {num(s.unverified_users) > 0 && (
                <div className="flex items-center gap-2 rounded-2xl border border-amber-200 bg-amber-50 px-4 py-3 text-xs font-semibold text-amber-800 dark:border-amber-500/40 dark:bg-amber-500/15 dark:text-amber-200">
                  <AlertTriangle className="h-4 w-4 shrink-0" />
                  {num(s.unverified_users)} account(s) pending email OTP verification.
                </div>
              )}
              {num(s.inactive_drivers) > 0 && (
                <div className="flex items-center gap-2 rounded-2xl border border-rose-200 bg-rose-50 px-4 py-3 text-xs font-semibold text-rose-800 dark:border-rose-500/40 dark:bg-rose-500/15 dark:text-rose-200">
                  <AlertTriangle className="h-4 w-4 shrink-0" />
                  {num(s.inactive_drivers)} suspended driver account(s).
                </div>
              )}
            </div>
          )}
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
