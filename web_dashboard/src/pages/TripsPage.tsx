import React, { useEffect, useMemo, useState } from 'react';
import { Download, Filter, RefreshCw, Truck } from 'lucide-react';
import { useApp } from '../context/AppContext';
import { StatusBadge, SyncBadge } from '../components/ui/Badge';
import { EmptyState } from '../components/ui/EmptyState';
import { fetchLiveTrips } from '../services/liveDataService';
import type { Trip, TripStatus } from '../types';
import { downloadCSV } from '../utils/exports';
import { formatDate, formatINR } from '../utils/format';

const PAGE_SIZE = 10;

/**
 * Strictly read-only Trip Monitoring page for Main Admin.
 * Drivers create and manage trips inside the TempoTrack Android app.
 */
export const TripsPage: React.FC = () => {
  const { t, searchQuery, setSearchQuery, notify } = useApp();
  const [statusFilter, setStatusFilter] = useState<'ALL' | TripStatus>('ALL');
  const [page, setPage] = useState(1);
  const [trips, setTrips] = useState<Trip[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = async () => {
    setLoading(true);
    setError(null);
    try {
      setTrips(await fetchLiveTrips());
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to load live trips.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const filtered = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return trips.filter((trip) => {
      if (statusFilter !== 'ALL' && trip.status !== statusFilter) return false;
      if (!q) return true;
      return (
        trip.tripCode.toLowerCase().includes(q) ||
        trip.pickupCompany.toLowerCase().includes(q) ||
        trip.destinationCompany.toLowerCase().includes(q) ||
        trip.goods.some((g) => g.itemName.toLowerCase().includes(q))
      );
    });
  }, [trips, searchQuery, statusFilter]);

  const totalPages = Math.max(1, Math.ceil(filtered.length / PAGE_SIZE));
  const currentPage = Math.min(page, totalPages);
  const pageItems = filtered.slice((currentPage - 1) * PAGE_SIZE, currentPage * PAGE_SIZE);

  const handleExportTrips = () => {
    downloadCSV(
      `tempotrack-trips-${new Date().toISOString().slice(0, 10)}.csv`,
      ['Trip ID', 'Date', 'Pickup', 'Destination', 'Goods', 'Distance (km)', 'Revenue (INR)', 'Paid (INR)', 'Balance (INR)', 'Status'],
      filtered.map((trip) => [
        trip.tripCode,
        trip.tripDate,
        trip.pickupCompany,
        trip.destinationCompany,
        trip.goods.map((g) => `${g.itemName} (${g.quantity} ${g.unit})`).join('; '),
        trip.distanceKm,
        trip.totalRevenue,
        trip.paidAmount,
        trip.totalRevenue - trip.paidAmount,
        trip.status,
      ])
    );
    notify(`Exported ${filtered.length} trip(s) to CSV.`, 'success');
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="flex items-center gap-2 text-2xl font-bold tracking-tight text-ink-primary dark:text-white">
            <Truck className="h-6 w-6 text-brand-blue" />
            {t('nav_trips')}
          </h1>
          <p className="mt-1 text-sm text-ink-secondary dark:text-slate-300">
            Read-only platform trip monitoring • {t('liveSupabase')}
          </p>
        </div>
        <div className="flex flex-wrap gap-2">
          <button type="button" onClick={() => void load()} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
            <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
            {t('refresh')}
          </button>
          <button type="button" onClick={handleExportTrips} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
            <Download className="h-3.5 w-3.5 text-brand-blue dark:text-brand-cyan" />
            {t('exportCsv')}
          </button>
        </div>
      </div>

      {error && (
        <div className="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-xs font-medium text-rose-700 dark:border-rose-500/40 dark:bg-rose-500/15 dark:text-rose-200">
          {error}
        </div>
      )}

      <div className="flex flex-wrap items-center gap-2">
        <span className="inline-flex items-center gap-1 text-xs font-semibold text-ink-secondary dark:text-slate-300">
          <Filter className="h-3.5 w-3.5" />
          {t('col_status')}:
        </span>
        {(['ALL', 'Completed', 'In Progress', 'Planned', 'Cancelled'] as const).map((status) => (
          <button
            key={status}
            type="button"
            onClick={() => {
              setStatusFilter(status);
              setPage(1);
            }}
            className={`rounded-full px-3 py-1 text-xs font-semibold transition ${
              statusFilter === status
                ? 'bg-brand-blue text-white shadow-sm'
                : 'border border-slate-200 bg-white text-ink-secondary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-200'
            }`}
          >
            {status === 'ALL' ? t('all') : t(status === 'In Progress' ? 'status_InProgress' : `status_${status}`)}
          </button>
        ))}
      </div>

      {filtered.length === 0 ? (
        <EmptyState
          title={loading ? 'Loading trips...' : t('emptyTitle')}
          description={t('emptyDesc')}
          actionLabel={searchQuery || statusFilter !== 'ALL' ? t('all') : undefined}
          onAction={() => {
            setStatusFilter('ALL');
            setSearchQuery('');
            setPage(1);
          }}
        />
      ) : (
        <div className="overflow-hidden rounded-2xl border border-slate-200/80 bg-white shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <div className="overflow-x-auto">
            <table className="w-full min-w-[820px] text-left text-sm">
              <thead className="bg-slate-50 text-[11px] font-semibold uppercase tracking-wider text-ink-secondary dark:bg-navy-deep/70 dark:text-slate-300">
                <tr>
                  <th className="px-5 py-3.5">{t('col_tripId')}</th>
                  <th className="px-4 py-3.5">{t('col_route')}</th>
                  <th className="px-4 py-3.5">{t('col_goods')}</th>
                  <th className="px-4 py-3.5">{t('col_km')}</th>
                  <th className="px-4 py-3.5 text-right">{t('col_revenue')}</th>
                  <th className="px-4 py-3.5 text-right">{t('col_balance')}</th>
                  <th className="px-4 py-3.5">{t('col_status')}</th>
                  <th className="px-4 py-3.5">Sync</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                {pageItems.map((trip) => {
                  const balance = trip.totalRevenue - trip.paidAmount;
                  return (
                    <tr key={trip.id} className="hover:bg-slate-50/70 dark:hover:bg-white/[0.03]">
                      <td className="whitespace-nowrap px-5 py-4">
                        <p className="font-semibold text-ink-primary dark:text-white">{trip.tripCode}</p>
                        <p className="text-xs text-ink-secondary dark:text-slate-300">{formatDate(trip.tripDate)}</p>
                      </td>
                      <td className="px-4 py-4">
                        <p className="mb-1 text-[10px] font-bold uppercase tracking-wider text-brand-blue dark:text-brand-cyan">
                          {(trip.pickupLocationType ?? 'company')} → {(trip.destinationLocationType ?? 'company')}
                          {trip.tripCategory ? ` • ${trip.tripCategory}` : ''}
                        </p>
                        <p className="font-medium text-ink-primary dark:text-slate-100">{trip.pickupCompany}</p>
                        <p className="text-xs text-ink-secondary dark:text-slate-300">→ {trip.destinationCompany}</p>
                      </td>
                      <td className="px-4 py-4">
                        <div className="flex flex-wrap gap-1">
                          {trip.goods.map((g) => (
                            <span key={g.id} className="rounded-md bg-slate-100 px-2 py-0.5 text-xs text-ink-primary dark:bg-navy-deep dark:text-slate-100">
                              {g.itemName} ({g.quantity} {g.unit})
                            </span>
                          ))}
                        </div>
                      </td>
                      <td className="tabular-nums whitespace-nowrap px-4 py-4 text-ink-secondary dark:text-slate-200">{trip.distanceKm} km</td>
                      <td className="tabular-nums whitespace-nowrap px-4 py-4 text-right font-semibold text-ink-primary dark:text-white">{formatINR(trip.totalRevenue)}</td>
                      <td className={`tabular-nums whitespace-nowrap px-4 py-4 text-right font-semibold ${balance > 0 ? 'text-rose-600 dark:text-rose-400' : 'text-emerald-600 dark:text-emerald-400'}`}>{formatINR(balance)}</td>
                      <td className="px-4 py-4"><StatusBadge status={trip.status} /></td>
                      <td className="px-4 py-4"><SyncBadge status={trip.syncStatus} /></td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
          <div className="flex items-center justify-between border-t border-slate-200/80 px-5 py-3 text-xs text-ink-secondary dark:border-navy-border dark:text-slate-300">
            <span>{(currentPage - 1) * PAGE_SIZE + 1}–{Math.min(currentPage * PAGE_SIZE, filtered.length)} / {filtered.length}</span>
            <div className="flex items-center gap-2">
              <button type="button" disabled={currentPage <= 1} onClick={() => setPage((p) => Math.max(1, p - 1))} className="rounded-lg border border-slate-200 px-3 py-1 font-semibold disabled:opacity-40 dark:border-slate-600 dark:text-slate-100">Prev</button>
              <span className="font-semibold text-ink-primary dark:text-white">{currentPage} / {totalPages}</span>
              <button type="button" disabled={currentPage >= totalPages} onClick={() => setPage((p) => Math.min(totalPages, p + 1))} className="rounded-lg border border-slate-200 px-3 py-1 font-semibold disabled:opacity-40 dark:border-slate-600 dark:text-slate-100">Next</button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
