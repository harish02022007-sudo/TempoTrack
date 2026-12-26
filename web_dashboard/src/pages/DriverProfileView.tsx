import React, { useCallback, useEffect, useState } from 'react';
import {
  Activity,
  ArrowLeft,
  CheckCircle2,
  CreditCard,
  Fuel,
  History,
  Mail,
  Phone,
  ShieldCheck,
  Truck,
  Users,
  Wallet,
  Wrench,
} from 'lucide-react';
import { apiRequest } from '../lib/apiClient';
import { KpiCard } from '../components/ui/KpiCard';
import { EmptyState } from '../components/ui/EmptyState';
import { formatINR } from '../utils/format';

interface DriverProfileResponse {
  driver: {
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
  };
  summary: Record<string, number>;
  vehicles: Array<{ id: string; registration_no: string; vehicle_name: string; fuel_type: string; is_active: boolean }>;
  customers: Array<{ id: string; customer_type: string; customer_name: string; phone: string | null; address: string | null }>;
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
  }>;
  payments: Array<{ id: string; payment_date: string; amount: number; payment_method: string; reference_no: string | null; trip_code: string }>;
  fuel_records: Array<{ id: string; purchase_date: string; fuel_station: string; litres: number; total_amount: number }>;
  expenses: Array<{ id: string; expense_date: string; category: string; description: string; amount: number }>;
  sessions: Array<{ id: string; device_info: string | null; created_at: string; expires_at: string }>;
  audit_logs: Array<{ id: string; event_type: string; event_status: string; created_at: string }>;
}

const num = (v: unknown) => Number(v ?? 0);
const fmtTime = (iso: string | null) =>
  iso ? new Date(iso).toLocaleString('en-IN', { dateStyle: 'medium', timeStyle: 'short' }) : '—';

interface Props {
  driverId: string;
  onBack: () => void;
  onToggleStatus: (id: string, name: string, nextActive: boolean) => void;
  refreshTick: number;
}

export const DriverProfileView: React.FC<Props> = ({
  driverId,
  onBack,
  onToggleStatus,
  refreshTick,
}) => {
  const [data, setData] = useState<DriverProfileResponse | null>(null);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [section, setSection] = useState<'trips' | 'finance' | 'vehicles' | 'security'>('trips');

  const load = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await apiRequest<DriverProfileResponse>(`/api/v1/admin/drivers/${driverId}/profile`);
      setData(res);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to load driver profile.');
    } finally {
      setLoading(false);
    }
  }, [driverId]);

  useEffect(() => {
    void load();
  }, [load, refreshTick]);

  if (loading) {
    return (
      <div className="rounded-3xl border border-slate-200 bg-white p-10 text-center text-sm text-slate-500 dark:border-navy-border dark:bg-navy-surface">
        Loading driver profile...
      </div>
    );
  }

  if (error || !data) {
    return (
      <div className="space-y-4">
        <button type="button" onClick={onBack} className="inline-flex items-center gap-1.5 text-xs font-semibold text-brand-blue hover:underline">
          <ArrowLeft className="h-4 w-4" /> Back to Drivers
        </button>
        <div className="rounded-2xl border border-rose-200 bg-rose-50 px-4 py-3 text-xs text-rose-700 dark:border-rose-500/40 dark:bg-rose-500/15 dark:text-rose-200">
          {error || 'Driver not found.'}
        </div>
      </div>
    );
  }

  const d = data.driver;
  const s = data.summary;

  return (
    <div className="space-y-5">
      <button
        type="button"
        onClick={onBack}
        className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3 py-1.5 text-xs font-semibold text-ink-primary transition hover:bg-slate-50 dark:border-slate-600 dark:bg-navy-surface dark:text-white"
      >
        <ArrowLeft className="h-3.5 w-3.5" /> Back to Drivers
      </button>

      {/* Personal Profile Header */}
      <div className="flex flex-col gap-4 rounded-3xl border border-slate-200 bg-white p-6 dark:border-navy-border dark:bg-navy-surface md:flex-row md:items-center md:justify-between">
        <div className="space-y-2">
          <div className="flex flex-wrap items-center gap-2.5">
            <h2 className="text-2xl font-extrabold text-ink-primary dark:text-white">{d.full_name}</h2>
            <span className={`rounded-full px-2.5 py-0.5 text-[11px] font-bold ${d.is_active ? 'bg-emerald-100 text-emerald-700 dark:bg-emerald-500/20 dark:text-emerald-300' : 'bg-rose-100 text-rose-700 dark:bg-rose-500/20 dark:text-rose-300'}`}>
              {d.is_active ? 'Active' : 'Suspended'}
            </span>
            <span className={`inline-flex items-center gap-1 rounded-full px-2.5 py-0.5 text-[11px] font-bold ${d.is_email_verified ? 'bg-cyan-100 text-cyan-800 dark:bg-cyan-500/20 dark:text-cyan-300' : 'bg-amber-100 text-amber-800 dark:bg-amber-500/20 dark:text-amber-300'}`}>
              {d.is_email_verified ? <><CheckCircle2 className="h-3 w-3" /> Email Verified</> : 'Email Unverified'}
            </span>
          </div>
          <div className="flex flex-wrap gap-4 text-xs text-ink-secondary dark:text-slate-300">
            <span className="inline-flex items-center gap-1.5"><Mail className="h-3.5 w-3.5" />{d.email || '—'}</span>
            <span className="inline-flex items-center gap-1.5"><Phone className="h-3.5 w-3.5" />{d.phone || 'No phone'}</span>
            <span>Language: <strong>{d.preferred_language === 'ta' ? 'தமிழ்' : 'English'}</strong></span>
            <span>Joined: {fmtTime(d.created_at)}</span>
            <span>Last Login: {fmtTime(d.last_login_at)}</span>
          </div>
          <p className="text-[11px] text-slate-400">User ID: {d.id}</p>
        </div>

        <button
          type="button"
          onClick={() => onToggleStatus(d.id, d.full_name, !d.is_active)}
          className={`shrink-0 rounded-xl px-4 py-2.5 text-xs font-semibold text-white transition ${
            d.is_active ? 'bg-rose-600 hover:bg-rose-700' : 'bg-emerald-600 hover:bg-emerald-700'
          }`}
        >
          {d.is_active ? 'Suspend Account' : 'Reactivate Account'}
        </button>
      </div>

      {/* KPI Summary */}
      <div className="grid gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <KpiCard title="Total Trips" value={String(num(s.total_trips))} subtitle={`${num(s.completed_trips)} completed • ${num(s.cancelled_trips)} cancelled`} icon={Truck} accent="blue" />
        <KpiCard title="Total Distance" value={`${num(s.total_distance_km).toFixed(1)} km`} subtitle={`${num(s.vehicle_count)} vehicles • ${num(s.customer_count)} customers`} icon={Users} accent="cyan" />
        <KpiCard title="Revenue Earned" value={formatINR(num(s.revenue_earned))} subtitle={`Collected: ${formatINR(num(s.payments_collected))}`} icon={Wallet} accent="emerald" />
        <KpiCard title={num(s.net_profit) < 0 ? 'Net Loss' : 'Net Profit'} value={formatINR(num(s.net_profit))} subtitle={`Pending: ${formatINR(num(s.outstanding_balance))} • Exp: ${formatINR(num(s.total_expenses))}`} icon={ShieldCheck} accent={num(s.net_profit) < 0 ? 'rose' : 'teal'} />
      </div>

      {/* Detail Tabs */}
      <div className="flex flex-wrap gap-2">
        {[
          { id: 'trips', label: `Trips (${data.trips.length})` },
          { id: 'finance', label: `Payments & Expenses (${data.payments.length + data.fuel_records.length + data.expenses.length})` },
          { id: 'vehicles', label: `Vehicles & Customers (${data.vehicles.length + data.customers.length})` },
          { id: 'security', label: `Sessions & Audit (${data.sessions.length + data.audit_logs.length})` },
        ].map((item) => (
          <button
            key={item.id}
            type="button"
            onClick={() => setSection(item.id as typeof section)}
            className={`rounded-xl px-3.5 py-2 text-xs font-semibold transition ${
              section === item.id
                ? 'bg-brand-blue text-white'
                : 'bg-white text-ink-secondary hover:bg-slate-100 dark:bg-navy-surface dark:text-slate-300'
            }`}
          >
            {item.label}
          </button>
        ))}
      </div>

      {/* Trips */}
      {section === 'trips' && (
        <div className="overflow-hidden rounded-3xl border border-slate-200 bg-white dark:border-navy-border dark:bg-navy-surface">
          {data.trips.length === 0 ? (
            <EmptyState title="No trips yet" description="This driver has not recorded any trips yet." />
          ) : (
            <div className="overflow-x-auto">
              <table className="min-w-full text-left text-xs">
                <thead className="bg-slate-50 dark:bg-navy-deep">
                  <tr>
                    <th className="px-4 py-3">Trip</th>
                    <th className="px-4 py-3">Route & Type</th>
                    <th className="px-4 py-3">Distance</th>
                    <th className="px-4 py-3">Revenue</th>
                    <th className="px-4 py-3">Status</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                  {data.trips.map((t) => (
                    <tr key={t.id}>
                      <td className="px-4 py-3"><p className="font-bold">{t.trip_code}</p><p className="text-[11px] text-slate-400">{t.trip_date}</p></td>
                      <td className="px-4 py-3">
                        <p className="text-[10px] font-bold uppercase text-brand-blue dark:text-cyan-300">{t.pickup_location_type} → {t.destination_location_type} • {t.trip_category}</p>
                        <p>{t.pickup_location_name || '—'} → {t.destination_location_name || '—'}</p>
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

      {/* Finance */}
      {section === 'finance' && (
        <div className="grid gap-5 lg:grid-cols-3">
          <div className="rounded-3xl border border-slate-200 bg-white p-4 dark:border-navy-border dark:bg-navy-surface">
            <h4 className="mb-3 flex items-center gap-2 text-sm font-bold"><CreditCard className="h-4 w-4 text-teal-500" />Payments ({data.payments.length})</h4>
            {data.payments.length === 0 ? <p className="text-xs text-slate-400">No payments recorded.</p> : data.payments.map((p) => (
              <div key={p.id} className="mb-2 flex justify-between border-b border-slate-100 pb-2 text-xs last:border-0 dark:border-navy-border">
                <div><p className="font-semibold">{p.trip_code}</p><p className="text-[11px] text-slate-400">{p.payment_date} • {p.payment_method}</p></div>
                <span className="font-bold text-teal-600 dark:text-teal-300">{formatINR(num(p.amount))}</span>
              </div>
            ))}
          </div>
          <div className="rounded-3xl border border-slate-200 bg-white p-4 dark:border-navy-border dark:bg-navy-surface">
            <h4 className="mb-3 flex items-center gap-2 text-sm font-bold"><Fuel className="h-4 w-4 text-amber-500" />Diesel ({data.fuel_records.length})</h4>
            {data.fuel_records.length === 0 ? <p className="text-xs text-slate-400">No fuel records.</p> : data.fuel_records.map((f) => (
              <div key={f.id} className="mb-2 flex justify-between border-b border-slate-100 pb-2 text-xs last:border-0 dark:border-navy-border">
                <div><p className="font-semibold">{f.fuel_station} ({num(f.litres).toFixed(1)} L)</p><p className="text-[11px] text-slate-400">{f.purchase_date}</p></div>
                <span className="font-bold text-amber-600">{formatINR(num(f.total_amount))}</span>
              </div>
            ))}
          </div>
          <div className="rounded-3xl border border-slate-200 bg-white p-4 dark:border-navy-border dark:bg-navy-surface">
            <h4 className="mb-3 flex items-center gap-2 text-sm font-bold"><Wrench className="h-4 w-4 text-rose-500" />Expenses ({data.expenses.length})</h4>
            {data.expenses.length === 0 ? <p className="text-xs text-slate-400">No expenses recorded.</p> : data.expenses.map((e) => (
              <div key={e.id} className="mb-2 flex justify-between border-b border-slate-100 pb-2 text-xs last:border-0 dark:border-navy-border">
                <div><p className="font-semibold">{e.category}</p><p className="text-[11px] text-slate-400">{e.description} • {e.expense_date}</p></div>
                <span className="font-bold text-rose-600">{formatINR(num(e.amount))}</span>
              </div>
            ))}
          </div>
        </div>
      )}

      {/* Vehicles & Customers */}
      {section === 'vehicles' && (
        <div className="grid gap-5 lg:grid-cols-2">
          <div className="rounded-3xl border border-slate-200 bg-white p-4 dark:border-navy-border dark:bg-navy-surface">
            <h4 className="mb-3 text-sm font-bold">Owned Vehicles ({data.vehicles.length})</h4>
            {data.vehicles.length === 0 ? <p className="text-xs text-slate-400">No vehicles registered.</p> : data.vehicles.map((v) => (
              <div key={v.id} className="mb-2 flex justify-between border-b border-slate-100 pb-2 text-xs last:border-0 dark:border-navy-border">
                <div><p className="font-bold">{v.registration_no}</p><p className="text-[11px] text-slate-400">{v.vehicle_name} • {v.fuel_type}</p></div>
                <span className="font-semibold">{v.is_active ? 'Active' : 'Inactive'}</span>
              </div>
            ))}
          </div>
          <div className="rounded-3xl border border-slate-200 bg-white p-4 dark:border-navy-border dark:bg-navy-surface">
            <h4 className="mb-3 text-sm font-bold">Saved Customers ({data.customers.length})</h4>
            {data.customers.length === 0 ? <p className="text-xs text-slate-400">No saved customers.</p> : data.customers.map((c) => (
              <div key={c.id} className="mb-2 border-b border-slate-100 pb-2 text-xs last:border-0 dark:border-navy-border">
                <p className="font-bold">{c.customer_name} <span className="font-normal text-slate-400">({c.customer_type})</span></p>
                <p className="text-[11px] text-slate-400">{c.phone || 'No phone'} • {c.address || 'No address'}</p>
              </div>
            ))}
          </div>
        </div>
      )}

      {/* Sessions & Audit */}
      {section === 'security' && (
        <div className="grid gap-5 lg:grid-cols-2">
          <div className="rounded-3xl border border-slate-200 bg-white p-4 dark:border-navy-border dark:bg-navy-surface">
            <h4 className="mb-3 flex items-center gap-2 text-sm font-bold"><Activity className="h-4 w-4 text-teal-500" />Active JWT Sessions ({data.sessions.length})</h4>
            {data.sessions.length === 0 ? <p className="text-xs text-slate-400">No active sessions.</p> : data.sessions.map((sess) => (
              <div key={sess.id} className="mb-2 border-b border-slate-100 pb-2 text-xs last:border-0 dark:border-navy-border">
                <p className="font-semibold">{sess.device_info || 'Unknown device'}</p>
                <p className="text-[11px] text-slate-400">Started {fmtTime(sess.created_at)} • Expires {fmtTime(sess.expires_at)}</p>
              </div>
            ))}
          </div>
          <div className="rounded-3xl border border-slate-200 bg-white p-4 dark:border-navy-border dark:bg-navy-surface">
            <h4 className="mb-3 flex items-center gap-2 text-sm font-bold"><History className="h-4 w-4 text-brand-blue" />Auth Audit Trail ({data.audit_logs.length})</h4>
            {data.audit_logs.length === 0 ? <p className="text-xs text-slate-400">No auth events.</p> : data.audit_logs.map((l) => (
              <div key={l.id} className="mb-2 flex justify-between border-b border-slate-100 pb-2 text-xs last:border-0 dark:border-navy-border">
                <span className="font-semibold">{l.event_type} ({l.event_status})</span>
                <span className="text-[11px] text-slate-400">{fmtTime(l.created_at)}</span>
              </div>
            ))}
          </div>
        </div>
      )}
    </div>
  );
};
