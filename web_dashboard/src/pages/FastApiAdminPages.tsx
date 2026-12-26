import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  Activity,
  CheckCircle2,
  Clock,
  Download,
  History,
  RefreshCw,
  RotateCcw,
} from 'lucide-react';
import { apiRequest } from '../lib/apiClient';
import { useApp } from '../context/AppContext';
import { EmptyState } from '../components/ui/EmptyState';
import { downloadCSV } from '../utils/exports';
import { formatINR } from '../utils/format';
import { DriverProfileView } from './DriverProfileView';

const num = (v: unknown) => Number(v ?? 0);
const fmtTime = (iso: string | null) =>
  iso ? new Date(iso).toLocaleString('en-IN', { dateStyle: 'medium', timeStyle: 'short' }) : '—';

const unique = (values: Array<string | null | undefined>) =>
  Array.from(new Set(values.filter((v): v is string => Boolean(v && v.trim())))).sort();

const filterCls =
  'rounded-xl border border-slate-200 bg-white px-2.5 py-1.5 text-xs font-medium text-ink-primary focus:border-brand-blue focus:outline-none dark:border-slate-600 dark:bg-navy-surface dark:text-white';

interface FullOverviewData {
  drivers: Array<{
    id: string;
    full_name: string;
    phone: string | null;
    is_active: boolean;
    email: string | null;
    is_email_verified: boolean;
    last_login_at: string | null;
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
}

interface MonitoringData {
  activity: Array<{
    id: string;
    event_type: string;
    event_status: string;
    email: string;
    user_name: string;
    role: string;
    created_at: string;
  }>;
  sessions: Array<{
    id: string;
    device_info: string | null;
    created_at: string;
    expires_at: string;
    revoked_at: string | null;
    is_active: boolean;
    email: string;
    user_name: string;
    platform_role: string;
  }>;
  audit_logs: Array<{
    id: string;
    entity_type: string;
    entity_id: string;
    action: string;
    actor_name: string;
    created_at: string;
  }>;
  sync_logs: Array<{
    id: string;
    entity_type: string;
    operation: string;
    status: string;
    retry_count: number;
    error_message: string | null;
    created_at: string;
    driver_name: string;
  }>;
}

function useFullOverview() {
  const [data, setData] = useState<FullOverviewData | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const year = new Date().getFullYear();
      const res = await apiRequest<FullOverviewData>(
        `/api/v1/admin/full-overview?start_date=${year}-01-01&end_date=${year}-12-31`
      );
      setData(res);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to load live data.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  return { data, loading, error, reload: load };
}

function useMonitoring() {
  const [data, setData] = useState<MonitoringData | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await apiRequest<MonitoringData>('/api/v1/admin/platform-monitoring');
      setData(res);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to load platform monitoring data.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void load();
  }, [load]);

  return { data, loading, error, reload: load };
}

const PageHeader: React.FC<{ title: string; subtitle: string; onRefresh: () => void; loading: boolean; onCsv?: () => void }> = ({
  title,
  subtitle,
  onRefresh,
  loading,
  onCsv,
}) => (
  <div className="flex flex-wrap items-center justify-between gap-3">
    <div>
      <h1 className="text-2xl font-extrabold text-ink-primary dark:text-white">{title}</h1>
      <p className="mt-0.5 text-xs text-ink-secondary dark:text-slate-300">{subtitle}</p>
    </div>
    <div className="flex items-center gap-2">
      {onCsv && (
        <button
          type="button"
          onClick={onCsv}
          className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3 py-1.5 text-xs font-semibold dark:border-slate-600 dark:bg-navy-surface"
        >
          <Download className="h-3.5 w-3.5" /> CSV
        </button>
      )}
      <button
        type="button"
        onClick={onRefresh}
        disabled={loading}
        className="inline-flex items-center gap-1.5 rounded-xl bg-brand-blue px-3.5 py-1.5 text-xs font-semibold text-white disabled:opacity-60"
      >
        <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} /> Refresh
      </button>
    </div>
  </div>
);

const ClearBtn: React.FC<{ onClick: () => void }> = ({ onClick }) => (
  <button
    type="button"
    onClick={onClick}
    className="inline-flex items-center gap-1 rounded-xl border border-slate-200 bg-white px-2.5 py-1.5 text-xs font-semibold text-ink-secondary hover:bg-slate-50 dark:border-slate-600 dark:bg-navy-surface dark:text-slate-300"
  >
    <RotateCcw className="h-3 w-3" /> Clear
  </button>
);

const inDateRange = (dateStr: string, from: string, to: string) => {
  if (from && dateStr < from) return false;
  if (to && dateStr > to) return false;
  return true;
};

export const FastApiDriversPage: React.FC = () => {
  const { searchQuery, notify } = useApp();
  const { data, loading, error, reload } = useFullOverview();
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [pending, setPending] = useState<{ id: string; name: string; nextActive: boolean } | null>(null);
  const [reason, setReason] = useState('');
  const [tick, setTick] = useState(0);

  const confirmStatus = async () => {
    if (!pending) return;
    try {
      await apiRequest(`/api/v1/admin/drivers/${pending.id}/status`, {
        method: 'PATCH',
        body: JSON.stringify({ is_active: pending.nextActive, reason: reason.trim() || null }),
      });
      notify(`${pending.name} ${pending.nextActive ? 'reactivated' : 'suspended'}.`, 'success');
      setPending(null);
      setReason('');
      setTick((v) => v + 1);
      await reload();
    } catch (err) {
      notify(err instanceof Error ? err.message : 'Status update failed.', 'warning');
    }
  };

  if (selectedId) {
    return (
      <div className="space-y-4">
        <DriverProfileView
          driverId={selectedId}
          refreshTick={tick}
          onBack={() => setSelectedId(null)}
          onToggleStatus={(id, name, nextActive) => setPending({ id, name, nextActive })}
        />
        {pending && (
          <StatusModal
            pending={pending}
            reason={reason}
            setReason={setReason}
            onClose={() => setPending(null)}
            onConfirm={() => void confirmStatus()}
          />
        )}
      </div>
    );
  }

  const q = searchQuery.trim().toLowerCase();
  const rows = (data?.drivers ?? []).filter(
    (d) => !q || d.full_name.toLowerCase().includes(q) || (d.email ?? '').toLowerCase().includes(q) || (d.phone ?? '').toLowerCase().includes(q)
  );

  return (
    <div className="space-y-5">
      <PageHeader
        title="Driver Management"
        subtitle="Click any driver to open their full profile, trips, payments, expenses & sessions."
        onRefresh={() => void reload()}
        loading={loading}
      />
      {error && <div className="rounded-xl bg-rose-50 px-4 py-3 text-xs text-rose-700 dark:bg-rose-500/15 dark:text-rose-200">{error}</div>}
      <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
        {rows.length === 0 ? (
          <EmptyState title={loading ? 'Loading drivers...' : 'No drivers found'} description="Registered drivers appear here in real time." />
        ) : (
          <div className="overflow-x-auto">
            <table className="min-w-full text-left text-xs">
              <thead className="bg-slate-50 dark:bg-navy-deep">
                <tr>
                  <th className="px-4 py-3">Driver</th>
                  <th className="px-4 py-3">Email / Verified</th>
                  <th className="px-4 py-3">Trips</th>
                  <th className="px-4 py-3">Revenue</th>
                  <th className="px-4 py-3">Collected</th>
                  <th className="px-4 py-3">Last Login</th>
                  <th className="px-4 py-3">Status</th>
                  <th className="px-4 py-3">Action</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                {rows.map((d) => (
                  <tr
                    key={d.id}
                    onClick={() => setSelectedId(d.id)}
                    className="cursor-pointer transition hover:bg-blue-50/60 dark:hover:bg-navy-deep/70"
                  >
                    <td className="px-4 py-3">
                      <p className="font-bold text-brand-blue hover:underline dark:text-cyan-300">{d.full_name}</p>
                      <p className="text-[11px] text-slate-400">{d.phone || 'No phone'}</p>
                    </td>
                    <td className="px-4 py-3">
                      <p>{d.email || '—'}</p>
                      <span className={`inline-flex items-center gap-1 text-[10px] font-semibold ${d.is_email_verified ? 'text-emerald-600' : 'text-amber-600'}`}>
                        {d.is_email_verified ? <><CheckCircle2 className="h-3 w-3" /> Verified</> : 'Unverified'}
                      </span>
                    </td>
                    <td className="px-4 py-3 font-semibold">{d.trip_count}</td>
                    <td className="px-4 py-3 font-bold text-emerald-600 dark:text-emerald-400">{formatINR(num(d.revenue_earned))}</td>
                    <td className="px-4 py-3">{formatINR(num(d.payments_collected))}</td>
                    <td className="px-4 py-3 text-slate-500">{fmtTime(d.last_login_at)}</td>
                    <td className="px-4 py-3">
                      <span className={`rounded-full px-2 py-0.5 text-[10px] font-bold ${d.is_active ? 'bg-emerald-100 text-emerald-700 dark:bg-emerald-500/20 dark:text-emerald-300' : 'bg-rose-100 text-rose-700 dark:bg-rose-500/20 dark:text-rose-300'}`}>
                        {d.is_active ? 'Active' : 'Suspended'}
                      </span>
                    </td>
                    <td className="px-4 py-3" onClick={(e) => e.stopPropagation()}>
                      <button
                        type="button"
                        onClick={() => setPending({ id: d.id, name: d.full_name, nextActive: !d.is_active })}
                        className={`rounded-lg px-2.5 py-1 text-[11px] font-semibold ${d.is_active ? 'bg-rose-50 text-rose-700 dark:bg-rose-500/20 dark:text-rose-300' : 'bg-emerald-50 text-emerald-700 dark:bg-emerald-500/20 dark:text-emerald-300'}`}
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
      {pending && (
        <StatusModal
          pending={pending}
          reason={reason}
          setReason={setReason}
          onClose={() => setPending(null)}
          onConfirm={() => void confirmStatus()}
        />
      )}
    </div>
  );
};

const StatusModal: React.FC<{
  pending: { id: string; name: string; nextActive: boolean };
  reason: string;
  setReason: (v: string) => void;
  onClose: () => void;
  onConfirm: () => void;
}> = ({ pending, reason, setReason, onClose, onConfirm }) => (
  <div className="fixed inset-0 z-50 flex items-center justify-center bg-black/60 p-4">
    <div className="w-full max-w-md rounded-2xl border border-slate-200 bg-white p-6 shadow-xl dark:border-navy-border dark:bg-navy-surface">
      <h3 className="text-lg font-bold">{pending.nextActive ? 'Reactivate Driver?' : 'Suspend Driver Account?'}</h3>
      <p className="mt-2 text-xs text-slate-500 dark:text-slate-300">
        {pending.nextActive
          ? `${pending.name} will regain access immediately.`
          : `${pending.name} will be logged out of all JWT sessions immediately. All records remain preserved.`}
      </p>
      <textarea
        value={reason}
        onChange={(e) => setReason(e.target.value)}
        placeholder="Optional reason..."
        rows={2}
        className="mt-3 w-full rounded-xl border border-slate-200 bg-slate-50 p-2.5 text-xs dark:border-slate-600 dark:bg-navy-deep dark:text-white"
      />
      <div className="mt-4 flex justify-end gap-2">
        <button type="button" onClick={onClose} className="rounded-xl border border-slate-200 px-3.5 py-2 text-xs font-semibold dark:border-slate-600">Cancel</button>
        <button type="button" onClick={onConfirm} className={`rounded-xl px-4 py-2 text-xs font-semibold text-white ${pending.nextActive ? 'bg-emerald-600' : 'bg-rose-600'}`}>
          {pending.nextActive ? 'Reactivate' : 'Suspend Now'}
        </button>
      </div>
    </div>
  </div>
);

export const FastApiTripsPage: React.FC = () => {
  const { searchQuery } = useApp();
  const { data, loading, error, reload } = useFullOverview();
  const [driver, setDriver] = useState('');
  const [status, setStatus] = useState('');
  const [category, setCategory] = useState('');
  const [from, setFrom] = useState('');
  const [to, setTo] = useState('');

  const all = data?.trips ?? [];
  const drivers = useMemo(() => unique(all.map((t) => t.driver_name)), [all]);
  const categories = useMemo(() => unique(all.map((t) => t.trip_category)), [all]);
  const statuses = useMemo(() => unique(all.map((t) => t.status)), [all]);

  const q = searchQuery.trim().toLowerCase();
  const rows = all.filter(
    (t) =>
      (!driver || t.driver_name === driver) &&
      (!status || t.status === status) &&
      (!category || t.trip_category === category) &&
      inDateRange(t.trip_date, from, to) &&
      (!q ||
        t.trip_code.toLowerCase().includes(q) ||
        t.driver_name.toLowerCase().includes(q) ||
        (t.pickup_location_name ?? '').toLowerCase().includes(q) ||
        (t.destination_location_name ?? '').toLowerCase().includes(q))
  );
  const totalRev = rows.reduce((a, t) => a + num(t.total_revenue), 0);

  return (
    <div className="space-y-4">
      <PageHeader
        title="Trip Monitoring"
        subtitle={`${rows.length} trip(s) • Total Value: ${formatINR(totalRev)}`}
        onRefresh={() => void reload()}
        loading={loading}
        onCsv={() => downloadCSV('trips.csv', ['Code', 'Date', 'Driver', 'Category', 'Route', 'Km', 'Revenue', 'Status'], rows.map((t) => [t.trip_code, t.trip_date, t.driver_name, t.trip_category, `${t.pickup_location_name ?? ''} -> ${t.destination_location_name ?? ''}`, t.distance_km, t.total_revenue, t.status]))}
      />
      <div className="flex flex-wrap items-center gap-2 rounded-2xl border border-slate-200 bg-white p-3 dark:border-navy-border dark:bg-navy-surface">
        <select value={driver} onChange={(e) => setDriver(e.target.value)} className={filterCls}>
          <option value="">All Drivers</option>
          {drivers.map((d) => <option key={d} value={d}>{d}</option>)}
        </select>
        <select value={status} onChange={(e) => setStatus(e.target.value)} className={filterCls}>
          <option value="">All Statuses</option>
          {statuses.map((s) => <option key={s} value={s}>{s}</option>)}
        </select>
        <select value={category} onChange={(e) => setCategory(e.target.value)} className={filterCls}>
          <option value="">All Categories</option>
          {categories.map((c) => <option key={c} value={c}>{c}</option>)}
        </select>
        <input type="date" value={from} onChange={(e) => setFrom(e.target.value)} className={filterCls} />
        <input type="date" value={to} onChange={(e) => setTo(e.target.value)} className={filterCls} />
        <ClearBtn onClick={() => { setDriver(''); setStatus(''); setCategory(''); setFrom(''); setTo(''); }} />
      </div>
      {error && <div className="rounded-xl bg-rose-50 px-4 py-3 text-xs text-rose-700">{error}</div>}
      <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
        {rows.length === 0 ? <EmptyState title={loading ? 'Loading trips...' : 'No trips found'} description="Try adjusting your filters." /> : (
          <div className="overflow-x-auto">
            <table className="min-w-full text-left text-xs">
              <thead className="bg-slate-50 dark:bg-navy-deep"><tr><th className="px-4 py-3">Trip</th><th className="px-4 py-3">Driver</th><th className="px-4 py-3">Route & Type</th><th className="px-4 py-3">Distance</th><th className="px-4 py-3">Revenue</th><th className="px-4 py-3">Status</th></tr></thead>
              <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                {rows.map((t) => (
                  <tr key={t.id}>
                    <td className="px-4 py-3"><p className="font-bold">{t.trip_code}</p><p className="text-[11px] text-slate-400">{t.trip_date}</p></td>
                    <td className="px-4 py-3 font-medium">{t.driver_name}</td>
                    <td className="px-4 py-3"><p className="text-[10px] font-bold uppercase text-brand-blue dark:text-cyan-300">{t.pickup_location_type} → {t.destination_location_type} • {t.trip_category}</p><p>{t.pickup_location_name || '—'} → {t.destination_location_name || '—'}</p></td>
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
    </div>
  );
};

export const FastApiPaymentsPage: React.FC = () => {
  const { searchQuery } = useApp();
  const { data, loading, error, reload } = useFullOverview();
  const [driver, setDriver] = useState('');
  const [method, setMethod] = useState('');
  const [from, setFrom] = useState('');
  const [to, setTo] = useState('');

  const all = data?.payments ?? [];
  const drivers = useMemo(() => unique(all.map((p) => p.driver_name)), [all]);
  const methods = useMemo(() => unique(all.map((p) => p.payment_method)), [all]);
  const q = searchQuery.trim().toLowerCase();

  const rows = all.filter(
    (p) =>
      (!driver || p.driver_name === driver) &&
      (!method || p.payment_method === method) &&
      inDateRange(p.payment_date, from, to) &&
      (!q || p.driver_name.toLowerCase().includes(q) || p.trip_code.toLowerCase().includes(q) || (p.reference_no ?? '').toLowerCase().includes(q))
  );
  const total = rows.reduce((acc, p) => acc + num(p.amount), 0);

  return (
    <div className="space-y-4">
      <PageHeader
        title="Payments (All Drivers)"
        subtitle={`${rows.length} record(s) • Total Collected: ${formatINR(total)}`}
        onRefresh={() => void reload()}
        loading={loading}
        onCsv={() => downloadCSV('payments.csv', ['Date', 'Driver', 'Trip', 'Method', 'Reference', 'Amount'], rows.map((p) => [p.payment_date, p.driver_name, p.trip_code, p.payment_method, p.reference_no ?? '', p.amount]))}
      />
      <div className="flex flex-wrap items-center gap-2 rounded-2xl border border-slate-200 bg-white p-3 dark:border-navy-border dark:bg-navy-surface">
        <select value={driver} onChange={(e) => setDriver(e.target.value)} className={filterCls}>
          <option value="">All Drivers</option>
          {drivers.map((d) => <option key={d} value={d}>{d}</option>)}
        </select>
        <select value={method} onChange={(e) => setMethod(e.target.value)} className={filterCls}>
          <option value="">All Methods</option>
          {methods.map((m) => <option key={m} value={m}>{m}</option>)}
        </select>
        <input type="date" value={from} onChange={(e) => setFrom(e.target.value)} className={filterCls} />
        <input type="date" value={to} onChange={(e) => setTo(e.target.value)} className={filterCls} />
        <ClearBtn onClick={() => { setDriver(''); setMethod(''); setFrom(''); setTo(''); }} />
      </div>
      {error && <div className="rounded-xl bg-rose-50 px-4 py-3 text-xs text-rose-700">{error}</div>}
      <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
        {rows.length === 0 ? <EmptyState title={loading ? 'Loading payments...' : 'No payments found'} description="Try adjusting your filters." /> : (
          <div className="overflow-x-auto">
            <table className="min-w-full text-left text-xs">
              <thead className="bg-slate-50 dark:bg-navy-deep"><tr><th className="px-4 py-3">Date</th><th className="px-4 py-3">Driver</th><th className="px-4 py-3">Trip</th><th className="px-4 py-3">Method</th><th className="px-4 py-3">Reference</th><th className="px-4 py-3">Amount</th></tr></thead>
              <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                {rows.map((p) => (
                  <tr key={p.id}><td className="px-4 py-3">{p.payment_date}</td><td className="px-4 py-3 font-semibold">{p.driver_name}</td><td className="px-4 py-3">{p.trip_code}</td><td className="px-4 py-3">{p.payment_method}</td><td className="px-4 py-3 text-slate-400">{p.reference_no || '—'}</td><td className="px-4 py-3 font-bold text-teal-600 dark:text-teal-300">{formatINR(num(p.amount))}</td></tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
};

export const FastApiFuelPage: React.FC = () => {
  const { searchQuery } = useApp();
  const { data, loading, error, reload } = useFullOverview();
  const [driver, setDriver] = useState('');
  const [method, setMethod] = useState('');
  const [from, setFrom] = useState('');
  const [to, setTo] = useState('');

  const all = data?.fuel_records ?? [];
  const drivers = useMemo(() => unique(all.map((f) => f.driver_name)), [all]);
  const methods = useMemo(() => unique(all.map((f) => f.payment_method)), [all]);
  const q = searchQuery.trim().toLowerCase();

  const rows = all.filter(
    (f) =>
      (!driver || f.driver_name === driver) &&
      (!method || f.payment_method === method) &&
      inDateRange(f.purchase_date, from, to) &&
      (!q || f.driver_name.toLowerCase().includes(q) || f.fuel_station.toLowerCase().includes(q))
  );
  const total = rows.reduce((acc, f) => acc + num(f.total_amount), 0);
  const litres = rows.reduce((acc, f) => acc + num(f.litres), 0);

  return (
    <div className="space-y-4">
      <PageHeader
        title="Fuel Records (All Drivers)"
        subtitle={`${rows.length} record(s) • ${litres.toFixed(1)} L • Total: ${formatINR(total)}`}
        onRefresh={() => void reload()}
        loading={loading}
        onCsv={() => downloadCSV('fuel.csv', ['Date', 'Driver', 'Station', 'Litres', 'Rate', 'Total', 'Method'], rows.map((f) => [f.purchase_date, f.driver_name, f.fuel_station, f.litres, f.price_per_litre, f.total_amount, f.payment_method]))}
      />
      <div className="flex flex-wrap items-center gap-2 rounded-2xl border border-slate-200 bg-white p-3 dark:border-navy-border dark:bg-navy-surface">
        <select value={driver} onChange={(e) => setDriver(e.target.value)} className={filterCls}>
          <option value="">All Drivers</option>
          {drivers.map((d) => <option key={d} value={d}>{d}</option>)}
        </select>
        <select value={method} onChange={(e) => setMethod(e.target.value)} className={filterCls}>
          <option value="">All Methods</option>
          {methods.map((m) => <option key={m} value={m}>{m}</option>)}
        </select>
        <input type="date" value={from} onChange={(e) => setFrom(e.target.value)} className={filterCls} />
        <input type="date" value={to} onChange={(e) => setTo(e.target.value)} className={filterCls} />
        <ClearBtn onClick={() => { setDriver(''); setMethod(''); setFrom(''); setTo(''); }} />
      </div>
      {error && <div className="rounded-xl bg-rose-50 px-4 py-3 text-xs text-rose-700">{error}</div>}
      <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
        {rows.length === 0 ? <EmptyState title={loading ? 'Loading fuel records...' : 'No fuel records found'} description="Try adjusting your filters." /> : (
          <div className="overflow-x-auto">
            <table className="min-w-full text-left text-xs">
              <thead className="bg-slate-50 dark:bg-navy-deep"><tr><th className="px-4 py-3">Date</th><th className="px-4 py-3">Driver</th><th className="px-4 py-3">Station</th><th className="px-4 py-3">Litres</th><th className="px-4 py-3">Method</th><th className="px-4 py-3">Total</th></tr></thead>
              <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                {rows.map((f) => (
                  <tr key={f.id}><td className="px-4 py-3">{f.purchase_date}</td><td className="px-4 py-3 font-semibold">{f.driver_name}</td><td className="px-4 py-3">{f.fuel_station}</td><td className="px-4 py-3">{num(f.litres).toFixed(1)} L</td><td className="px-4 py-3">{f.payment_method}</td><td className="px-4 py-3 font-bold text-amber-600">{formatINR(num(f.total_amount))}</td></tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
};

export const FastApiExpensesPage: React.FC = () => {
  const { searchQuery } = useApp();
  const { data, loading, error, reload } = useFullOverview();
  const [driver, setDriver] = useState('');
  const [category, setCategory] = useState('');
  const [from, setFrom] = useState('');
  const [to, setTo] = useState('');

  const all = data?.expenses ?? [];
  const drivers = useMemo(() => unique(all.map((e) => e.driver_name)), [all]);
  const categories = useMemo(() => unique(all.map((e) => e.category)), [all]);
  const q = searchQuery.trim().toLowerCase();

  const rows = all.filter(
    (e) =>
      (!driver || e.driver_name === driver) &&
      (!category || e.category === category) &&
      inDateRange(e.expense_date, from, to) &&
      (!q || e.driver_name.toLowerCase().includes(q) || e.category.toLowerCase().includes(q) || e.description.toLowerCase().includes(q))
  );
  const total = rows.reduce((acc, e) => acc + num(e.amount), 0);

  return (
    <div className="space-y-4">
      <PageHeader
        title="Expenses (All Drivers)"
        subtitle={`${rows.length} record(s) • Total: ${formatINR(total)}`}
        onRefresh={() => void reload()}
        loading={loading}
        onCsv={() => downloadCSV('expenses.csv', ['Date', 'Driver', 'Category', 'Description', 'Vendor', 'Amount'], rows.map((e) => [e.expense_date, e.driver_name, e.category, e.description, e.vendor ?? '', e.amount]))}
      />
      <div className="flex flex-wrap items-center gap-2 rounded-2xl border border-slate-200 bg-white p-3 dark:border-navy-border dark:bg-navy-surface">
        <select value={driver} onChange={(e) => setDriver(e.target.value)} className={filterCls}>
          <option value="">All Drivers</option>
          {drivers.map((d) => <option key={d} value={d}>{d}</option>)}
        </select>
        <select value={category} onChange={(e) => setCategory(e.target.value)} className={filterCls}>
          <option value="">All Categories</option>
          {categories.map((c) => <option key={c} value={c}>{c}</option>)}
        </select>
        <input type="date" value={from} onChange={(e) => setFrom(e.target.value)} className={filterCls} />
        <input type="date" value={to} onChange={(e) => setTo(e.target.value)} className={filterCls} />
        <ClearBtn onClick={() => { setDriver(''); setCategory(''); setFrom(''); setTo(''); }} />
      </div>
      {error && <div className="rounded-xl bg-rose-50 px-4 py-3 text-xs text-rose-700">{error}</div>}
      <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
        {rows.length === 0 ? <EmptyState title={loading ? 'Loading expenses...' : 'No expenses found'} description="Try adjusting your filters." /> : (
          <div className="overflow-x-auto">
            <table className="min-w-full text-left text-xs">
              <thead className="bg-slate-50 dark:bg-navy-deep"><tr><th className="px-4 py-3">Date</th><th className="px-4 py-3">Driver</th><th className="px-4 py-3">Category</th><th className="px-4 py-3">Description</th><th className="px-4 py-3">Vendor</th><th className="px-4 py-3">Amount</th></tr></thead>
              <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                {rows.map((e) => (
                  <tr key={e.id}><td className="px-4 py-3">{e.expense_date}</td><td className="px-4 py-3 font-semibold">{e.driver_name}</td><td className="px-4 py-3">{e.category}</td><td className="px-4 py-3">{e.description}</td><td className="px-4 py-3 text-slate-400">{e.vendor || '—'}</td><td className="px-4 py-3 font-bold text-rose-600">{formatINR(num(e.amount))}</td></tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>
    </div>
  );
};

export const FastApiActivityPage: React.FC = () => {
  const { searchQuery } = useApp();
  const { data, loading, error, reload } = useMonitoring();
  const [eventType, setEventType] = useState('');
  const [eventStatus, setEventStatus] = useState('');
  const [role, setRole] = useState('');

  const all = data?.activity ?? [];
  const types = useMemo(() => unique(all.map((a) => a.event_type)), [all]);
  const statuses = useMemo(() => unique(all.map((a) => a.event_status)), [all]);
  const roles = useMemo(() => unique(all.map((a) => a.role)), [all]);
  const q = searchQuery.trim().toLowerCase();

  const rows = all.filter(
    (a) =>
      (!eventType || a.event_type === eventType) &&
      (!eventStatus || a.event_status === eventStatus) &&
      (!role || a.role === role) &&
      (!q || a.user_name.toLowerCase().includes(q) || a.email.toLowerCase().includes(q) || a.event_type.toLowerCase().includes(q))
  );

  return (
    <div className="space-y-4">
      <PageHeader title="User Activity" subtitle={`${rows.length} event(s) from PostgreSQL`} onRefresh={() => void reload()} loading={loading} />
      <div className="flex flex-wrap items-center gap-2 rounded-2xl border border-slate-200 bg-white p-3 dark:border-navy-border dark:bg-navy-surface">
        <select value={eventType} onChange={(e) => setEventType(e.target.value)} className={filterCls}>
          <option value="">All Events</option>
          {types.map((t) => <option key={t} value={t}>{t}</option>)}
        </select>
        <select value={eventStatus} onChange={(e) => setEventStatus(e.target.value)} className={filterCls}>
          <option value="">All Outcomes</option>
          {statuses.map((s) => <option key={s} value={s}>{s}</option>)}
        </select>
        <select value={role} onChange={(e) => setRole(e.target.value)} className={filterCls}>
          <option value="">All Roles</option>
          {roles.map((r) => <option key={r} value={r}>{r}</option>)}
        </select>
        <ClearBtn onClick={() => { setEventType(''); setEventStatus(''); setRole(''); }} />
      </div>
      {error && <div className="rounded-xl bg-rose-50 px-4 py-3 text-xs text-rose-700">{error}</div>}
      <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
        {rows.length === 0 ? <EmptyState title={loading ? 'Loading activity...' : 'No activity found'} description="Try adjusting your filters." /> : (
          <div className="divide-y divide-slate-100 text-xs dark:divide-navy-border">
            {rows.map((a) => (
              <div key={a.id} className="flex flex-wrap items-center justify-between gap-2 px-5 py-3">
                <div className="flex items-center gap-3">
                  <Activity className="h-4 w-4 text-brand-blue" />
                  <div>
                    <p className="font-bold">{a.event_type} <span className="text-[10px] uppercase text-slate-400">({a.event_status})</span></p>
                    <p className="text-[11px] text-slate-400">{a.user_name} ({a.email}) • {a.role}</p>
                  </div>
                </div>
                <span className="text-[11px] text-slate-400">{fmtTime(a.created_at)}</span>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
};

export const FastApiSessionsPage: React.FC = () => {
  const { searchQuery } = useApp();
  const { data, loading, error, reload } = useMonitoring();
  const [state, setState] = useState<'all' | 'active' | 'ended'>('all');
  const [role, setRole] = useState('');

  const all = data?.sessions ?? [];
  const roles = useMemo(() => unique(all.map((s) => s.platform_role)), [all]);
  const q = searchQuery.trim().toLowerCase();

  const rows = all.filter(
    (s) =>
      (state === 'all' || (state === 'active' ? s.is_active : !s.is_active)) &&
      (!role || s.platform_role === role) &&
      (!q || s.user_name.toLowerCase().includes(q) || s.email.toLowerCase().includes(q) || (s.device_info ?? '').toLowerCase().includes(q))
  );

  return (
    <div className="space-y-4">
      <PageHeader title="Login Sessions" subtitle={`${rows.length} session(s) from PostgreSQL`} onRefresh={() => void reload()} loading={loading} />
      <div className="flex flex-wrap items-center gap-2 rounded-2xl border border-slate-200 bg-white p-3 dark:border-navy-border dark:bg-navy-surface">
        <select value={state} onChange={(e) => setState(e.target.value as 'all' | 'active' | 'ended')} className={filterCls}>
          <option value="all">All Sessions</option>
          <option value="active">Active Only</option>
          <option value="ended">Revoked / Expired</option>
        </select>
        <select value={role} onChange={(e) => setRole(e.target.value)} className={filterCls}>
          <option value="">All Roles</option>
          {roles.map((r) => <option key={r} value={r}>{r}</option>)}
        </select>
        <ClearBtn onClick={() => { setState('all'); setRole(''); }} />
      </div>
      {error && <div className="rounded-xl bg-rose-50 px-4 py-3 text-xs text-rose-700">{error}</div>}
      <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
        {rows.length === 0 ? <EmptyState title={loading ? 'Loading sessions...' : 'No sessions found'} description="Try adjusting your filters." /> : (
          <div className="divide-y divide-slate-100 text-xs dark:divide-navy-border">
            {rows.map((s) => (
              <div key={s.id} className="flex flex-wrap items-center justify-between gap-2 px-5 py-3">
                <div className="flex items-center gap-3">
                  <Clock className={`h-4 w-4 ${s.is_active ? 'text-emerald-500' : 'text-slate-400'}`} />
                  <div>
                    <p className="font-bold">{s.user_name} <span className="font-normal text-slate-400">({s.email})</span></p>
                    <p className="text-[11px] text-slate-400">{s.device_info || 'Unknown device'} • {s.platform_role}</p>
                  </div>
                </div>
                <div className="text-right text-[11px]">
                  <span className={`rounded-full px-2 py-0.5 text-[10px] font-bold ${s.is_active ? 'bg-emerald-100 text-emerald-700 dark:bg-emerald-500/20 dark:text-emerald-300' : 'bg-slate-200 text-slate-600 dark:bg-slate-700 dark:text-slate-300'}`}>
                    {s.is_active ? 'Active' : 'Revoked / Expired'}
                  </span>
                  <p className="mt-1 text-slate-400">{fmtTime(s.created_at)}</p>
                </div>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
};

export const FastApiAuditPage: React.FC = () => {
  const { searchQuery } = useApp();
  const { data, loading, error, reload } = useMonitoring();
  const [action, setAction] = useState('');
  const [entityType, setEntityType] = useState('');

  const all = data?.audit_logs ?? [];
  const actions = useMemo(() => unique(all.map((l) => l.action)), [all]);
  const entities = useMemo(() => unique(all.map((l) => l.entity_type)), [all]);
  const q = searchQuery.trim().toLowerCase();

  const rows = all.filter(
    (l) =>
      (!action || l.action === action) &&
      (!entityType || l.entity_type === entityType) &&
      (!q || l.actor_name.toLowerCase().includes(q) || l.entity_type.toLowerCase().includes(q) || l.entity_id.toLowerCase().includes(q))
  );

  return (
    <div className="space-y-4">
      <PageHeader title="Audit History" subtitle={`${rows.length} immutable record(s)`} onRefresh={() => void reload()} loading={loading} />
      <div className="flex flex-wrap items-center gap-2 rounded-2xl border border-slate-200 bg-white p-3 dark:border-navy-border dark:bg-navy-surface">
        <select value={action} onChange={(e) => setAction(e.target.value)} className={filterCls}>
          <option value="">All Actions</option>
          {actions.map((a) => <option key={a} value={a}>{a}</option>)}
        </select>
        <select value={entityType} onChange={(e) => setEntityType(e.target.value)} className={filterCls}>
          <option value="">All Entities</option>
          {entities.map((et) => <option key={et} value={et}>{et}</option>)}
        </select>
        <ClearBtn onClick={() => { setAction(''); setEntityType(''); }} />
      </div>
      {error && <div className="rounded-xl bg-rose-50 px-4 py-3 text-xs text-rose-700">{error}</div>}
      <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
        {rows.length === 0 ? <EmptyState title={loading ? 'Loading audit logs...' : 'No audit records found'} description="Try adjusting your filters." /> : (
          <div className="divide-y divide-slate-100 text-xs dark:divide-navy-border">
            {rows.map((l) => (
              <div key={l.id} className="flex flex-wrap items-center justify-between gap-2 px-5 py-3">
                <div className="flex items-center gap-3">
                  <History className="h-4 w-4 text-brand-blue" />
                  <div>
                    <p className="font-bold">{l.action} • {l.entity_type}</p>
                    <p className="text-[11px] text-slate-400">By {l.actor_name} • ID: {l.entity_id}</p>
                  </div>
                </div>
                <span className="text-[11px] text-slate-400">{fmtTime(l.created_at)}</span>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
};

export const FastApiSyncPage: React.FC = () => {
  const { searchQuery } = useApp();
  const { data, loading, error, reload } = useMonitoring();
  const [driver, setDriver] = useState('');
  const [status, setStatus] = useState('');
  const [entityType, setEntityType] = useState('');

  const all = data?.sync_logs ?? [];
  const drivers = useMemo(() => unique(all.map((s) => s.driver_name)), [all]);
  const statuses = useMemo(() => unique(all.map((s) => s.status)), [all]);
  const entities = useMemo(() => unique(all.map((s) => s.entity_type)), [all]);
  const q = searchQuery.trim().toLowerCase();

  const rows = all.filter(
    (s) =>
      (!driver || s.driver_name === driver) &&
      (!status || s.status === status) &&
      (!entityType || s.entity_type === entityType) &&
      (!q || s.driver_name.toLowerCase().includes(q) || s.entity_type.toLowerCase().includes(q) || (s.error_message ?? '').toLowerCase().includes(q))
  );

  return (
    <div className="space-y-4">
      <PageHeader title="Sync Monitoring" subtitle={`${rows.length} sync log(s) from PostgreSQL`} onRefresh={() => void reload()} loading={loading} />
      <div className="flex flex-wrap items-center gap-2 rounded-2xl border border-slate-200 bg-white p-3 dark:border-navy-border dark:bg-navy-surface">
        <select value={driver} onChange={(e) => setDriver(e.target.value)} className={filterCls}>
          <option value="">All Drivers</option>
          {drivers.map((d) => <option key={d} value={d}>{d}</option>)}
        </select>
        <select value={status} onChange={(e) => setStatus(e.target.value)} className={filterCls}>
          <option value="">All Statuses</option>
          {statuses.map((st) => <option key={st} value={st}>{st}</option>)}
        </select>
        <select value={entityType} onChange={(e) => setEntityType(e.target.value)} className={filterCls}>
          <option value="">All Entities</option>
          {entities.map((et) => <option key={et} value={et}>{et}</option>)}
        </select>
        <ClearBtn onClick={() => { setDriver(''); setStatus(''); setEntityType(''); }} />
      </div>
      {error && <div className="rounded-xl bg-rose-50 px-4 py-3 text-xs text-rose-700">{error}</div>}
      <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
        {rows.length === 0 ? <EmptyState title={loading ? 'Loading sync logs...' : 'No sync logs found'} description="Try adjusting your filters." /> : (
          <div className="divide-y divide-slate-100 text-xs dark:divide-navy-border">
            {rows.map((sl) => (
              <div key={sl.id} className="flex flex-wrap items-center justify-between gap-2 px-5 py-3">
                <div>
                  <p className="font-bold">{sl.driver_name} — {sl.entity_type} ({sl.operation})</p>
                  <p className="text-[11px] text-slate-400">Status: {sl.status} • Retries: {sl.retry_count}{sl.error_message ? ` • ${sl.error_message}` : ''}</p>
                </div>
                <span className="text-[11px] text-slate-400">{fmtTime(sl.created_at)}</span>
              </div>
            ))}
          </div>
        )}
      </div>
    </div>
  );
};
