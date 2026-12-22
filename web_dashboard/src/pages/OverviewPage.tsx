import React, { useEffect, useState } from 'react';
import {
  AlertCircle,
  ArrowRight,
  CreditCard,
  Fuel,
  Gauge,
  IndianRupee,
  RefreshCw,
  Route,
  TrendingUp,
  Truck,
  Wallet,
  Wrench,
} from 'lucide-react';
import { useApp } from '../context/AppContext';
import { KpiCard } from '../components/ui/KpiCard';
import { StatusBadge, SyncBadge } from '../components/ui/Badge';
import { EmptyState } from '../components/ui/EmptyState';
import {
  fetchLiveCompanies,
  fetchLiveExpenses,
  fetchLiveFuelRecords,
  fetchLivePayments,
  fetchLiveTrips,
} from '../services/liveDataService';
import type { Company, ExpenseRecord, FuelRecord, PaymentRecord, Trip } from '../types';
import { formatDate, formatINR } from '../utils/format';
import { MainAdminDashboard } from './MainAdminDashboard';

export const OverviewPage: React.FC = () => {
  const { t, setActivePage, userRole, roleLoading, activeBusiness } = useApp();

  if (roleLoading) {
    return (
      <div className="flex h-64 items-center justify-center text-sm font-medium text-ink-secondary dark:text-slate-300">
        Loading your role dashboard...
      </div>
    );
  }

  if (userRole === 'main_admin') {
    return <MainAdminDashboard />;
  }

  return (
    <RoleScopedLiveOverview
      roleTitle={t(`role_${userRole}`)}
      scopeLabel={activeBusiness ? activeBusiness.name : t(`scope_${userRole}`)}
      onNavigate={setActivePage}
    />
  );
};

const RoleScopedLiveOverview: React.FC<{
  roleTitle: string;
  scopeLabel: string;
  onNavigate: (page: 'trips' | 'payments' | 'fuel' | 'expenses') => void;
}> = ({ roleTitle, scopeLabel, onNavigate }) => {
  const { t, userRole } = useApp();
  const [trips, setTrips] = useState<Trip[]>([]);
  const [companies, setCompanies] = useState<Company[]>([]);
  const [payments, setPayments] = useState<PaymentRecord[]>([]);
  const [fuelRecords, setFuelRecords] = useState<FuelRecord[]>([]);
  const [expenses, setExpenses] = useState<ExpenseRecord[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = async () => {
    setLoading(true);
    setError(null);
    try {
      const [tr, co, pay, fu, ex] = await Promise.all([
        fetchLiveTrips(),
        fetchLiveCompanies(),
        fetchLivePayments(),
        fetchLiveFuelRecords(),
        fetchLiveExpenses(),
      ]);
      setTrips(tr);
      setCompanies(co);
      setPayments(pay);
      setFuelRecords(fu);
      setExpenses(ex);
    } catch (err) {
      const msg =
        err instanceof Error
          ? err.message
          : typeof err === 'object' && err !== null && 'message' in err
          ? String((err as { message: unknown }).message)
          : 'Failed to load live dashboard data.';
      setError(msg);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, [userRole]);

  const completedTrips = trips.filter((tr) => tr.status === 'Completed');
  const totalKm = completedTrips.reduce((s, tr) => s + tr.distanceKm, 0);
  const totalRevenue = completedTrips.reduce((s, tr) => s + tr.totalRevenue, 0);
  const totalCollected = payments.reduce((s, p) => s + p.amount, 0);
  const dieselPurchases = fuelRecords.reduce((s, f) => s + f.totalAmount, 0);
  const otherExpenses = expenses.reduce((s, e) => s + e.amount, 0);
  const totalExpenses = dieselPurchases + otherExpenses;
  const operatingProfit = totalRevenue - totalExpenses;
  const pendingBalance = companies.reduce((s, c) => s + c.pendingBalance, 0);

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="text-2xl font-bold tracking-tight text-ink-primary dark:text-white">
            {roleTitle} — {t('nav_overview')}
          </h1>
          <p className="mt-1 text-sm text-ink-secondary dark:text-slate-300">
            {scopeLabel} • {t('liveSupabase')}
          </p>
        </div>

        <div className="flex flex-wrap gap-2">
          <button
            type="button"
            onClick={() => void load()}
            className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100"
          >
            <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
            {t('refresh')}
          </button>
          <button
            type="button"
            onClick={() => onNavigate('payments')}
            className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100"
          >
            <CreditCard className="h-3.5 w-3.5 text-brand-teal" />
            {t('nav_payments')}
          </button>
          <button
            type="button"
            onClick={() => onNavigate('fuel')}
            className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100"
          >
            <Fuel className="h-3.5 w-3.5 text-brand-blue dark:text-brand-cyan" />
            {t('nav_fuel')}
          </button>
        </div>
      </div>

      {error && (
        <div className="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-xs font-medium text-rose-700 dark:border-rose-500/40 dark:bg-rose-500/15 dark:text-rose-200">
          {error}
        </div>
      )}

      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <KpiCard title={t('nav_trips')} value={String(completedTrips.length)} icon={Truck} accent="blue" subtitle={`${trips.length} total`} />
        <KpiCard title={t('col_km')} value={`${totalKm.toFixed(0)} km`} icon={Route} accent="cyan" subtitle={scopeLabel} />
        <KpiCard title={t('col_revenue')} value={formatINR(totalRevenue)} icon={IndianRupee} accent="teal" subtitle="Completed trips" />
        <KpiCard title={t('col_paid')} value={formatINR(totalCollected)} icon={Wallet} accent="emerald" subtitle={`${payments.length} payments`} />
      </div>

      {userRole !== 'driver' && (
        <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4">
          <KpiCard title={t('nav_fuel')} value={formatINR(dieselPurchases)} icon={Fuel} accent="blue" subtitle="Diesel purchases" />
          <KpiCard title={t('nav_expenses')} value={formatINR(otherExpenses)} icon={Wrench} accent="amber" subtitle="Maintenance & other" />
          <KpiCard title={t('kpi_monthProfit')} value={formatINR(operatingProfit)} icon={Gauge} accent="emerald" subtitle="Revenue − Expenses" />
          <KpiCard title={t('kpi_pendingPayments')} value={formatINR(pendingBalance)} icon={AlertCircle} accent="rose" subtitle="Outstanding" />
        </div>
      )}

      <div className="overflow-hidden rounded-2xl border border-slate-200/80 bg-white shadow-soft dark:border-navy-border dark:bg-navy-surface">
        <div className="flex items-center justify-between border-b border-slate-200/80 px-5 py-4 dark:border-navy-border">
          <h2 className="text-base font-bold text-ink-primary dark:text-white">{t('recentTrips')}</h2>
          <button
            type="button"
            onClick={() => onNavigate('trips')}
            className="inline-flex items-center gap-1 text-xs font-semibold text-brand-blue hover:underline dark:text-brand-cyan"
          >
            {t('viewAll')}
            <ArrowRight className="h-3.5 w-3.5" />
          </button>
        </div>
        {trips.length === 0 ? (
          <div className="p-6">
            <EmptyState
              title={loading ? 'Loading trips...' : t('emptyTitle')}
              description={t('emptyDesc')}
            />
          </div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full min-w-[660px] text-left text-sm">
              <thead className="bg-slate-50 text-[11px] font-semibold uppercase tracking-wider text-ink-secondary dark:bg-navy-deep/70 dark:text-slate-300">
                <tr>
                  <th className="px-5 py-3">{t('col_tripId')}</th>
                  <th className="px-4 py-3">{t('col_route')}</th>
                  <th className="px-4 py-3">{t('col_km')}</th>
                  <th className="px-4 py-3 text-right">{t('col_revenue')}</th>
                  <th className="px-4 py-3">{t('col_status')}</th>
                  <th className="px-4 py-3">Sync</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                {trips.slice(0, 6).map((trip) => (
                  <tr key={trip.id} className="hover:bg-slate-50/70 dark:hover:bg-white/[0.03]">
                    <td className="whitespace-nowrap px-5 py-3.5">
                      <p className="font-semibold text-ink-primary dark:text-white">{trip.tripCode}</p>
                      <p className="text-xs text-ink-secondary dark:text-slate-300">{formatDate(trip.tripDate)}</p>
                    </td>
                    <td className="px-4 py-3.5">
                      <p className="font-medium text-ink-primary dark:text-slate-100">{trip.pickupCompany}</p>
                      <p className="text-xs text-ink-secondary dark:text-slate-300">→ {trip.destinationCompany}</p>
                    </td>
                    <td className="tabular-nums whitespace-nowrap px-4 py-3.5 text-ink-secondary dark:text-slate-200">{trip.distanceKm} km</td>
                    <td className="tabular-nums whitespace-nowrap px-4 py-3.5 text-right font-semibold text-ink-primary dark:text-white">{formatINR(trip.totalRevenue)}</td>
                    <td className="px-4 py-3.5"><StatusBadge status={trip.status} /></td>
                    <td className="px-4 py-3.5"><SyncBadge status={trip.syncStatus} /></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {userRole !== 'driver' && (
        <div className="flex items-center gap-2 rounded-xl border border-slate-200 bg-white px-4 py-3 text-xs text-ink-secondary dark:border-navy-border dark:bg-navy-surface dark:text-slate-300">
          <TrendingUp className="h-4 w-4 text-brand-teal" />
          <span>{t('accountingNotice')}</span>
        </div>
      )}
    </div>
  );
};
