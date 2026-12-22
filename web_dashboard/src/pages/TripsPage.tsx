import React, { useEffect, useMemo, useState } from 'react';
import { Download, Filter, Plus, RefreshCw, Trash2, Truck } from 'lucide-react';
import { useApp } from '../context/AppContext';
import { StatusBadge, SyncBadge } from '../components/ui/Badge';
import { EmptyState } from '../components/ui/EmptyState';
import { createLiveTrip, fetchLiveCompanies, fetchLiveTrips } from '../services/liveDataService';
import type { Company, Trip, TripStatus } from '../types';
import { downloadCSV } from '../utils/exports';
import { formatDate, formatINR } from '../utils/format';

const PAGE_SIZE = 10;

export const TripsPage: React.FC = () => {
  const { t, searchQuery, setSearchQuery, notify, userRole, activeBusiness } = useApp();
  const [statusFilter, setStatusFilter] = useState<'ALL' | TripStatus>('ALL');
  const [page, setPage] = useState(1);
  const [trips, setTrips] = useState<Trip[]>([]);
  const [companies, setCompanies] = useState<Company[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  // Driver-only Add Trip modal state
  const [showAdd, setShowAdd] = useState(false);
  const [tripDate, setTripDate] = useState(() => new Date().toISOString().slice(0, 10));
  const [pickupId, setPickupId] = useState('');
  const [destId, setDestId] = useState('');
  const [distanceKm, setDistanceKm] = useState('');
  const [baseCharge, setBaseCharge] = useState('');
  const [extraCharge, setExtraCharge] = useState('0');
  const [newStatus, setNewStatus] = useState<TripStatus>('Completed');
  const [goods, setGoods] = useState([{ itemName: '', quantity: '1', unit: 'kg' }]);
  const [saving, setSaving] = useState(false);

  const load = async () => {
    setLoading(true);
    setError(null);
    try {
      const [tr, co] = await Promise.all([fetchLiveTrips(), fetchLiveCompanies()]);
      setTrips(tr);
      setCompanies(co);
      if (co.length > 0 && !pickupId) setPickupId(co[0].id);
      if (co.length > 0 && !destId) setDestId(co.length > 1 ? co[1].id : co[0].id);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to load live trips.');
    } finally {
      setLoading(false);
    }
  };

  const handleSaveTrip = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!activeBusiness) {
      notify('No active workspace linked yet.', 'warning');
      return;
    }
    const validItems = goods
      .map((g) => ({ itemName: g.itemName.trim(), quantity: Number(g.quantity), unit: g.unit }))
      .filter((g) => g.itemName.length > 0 && g.quantity > 0);
    if (validItems.length === 0) {
      notify('Add at least one goods item with quantity > 0.', 'warning');
      return;
    }
    setSaving(true);
    try {
      const code = `TRP-${new Date().getFullYear()}-${String(Date.now()).slice(-4)}`;
      await createLiveTrip({
        businessId: activeBusiness.id,
        tripCode: code,
        tripDate,
        pickupCompanyId: pickupId,
        destinationCompanyId: destId,
        distanceKm: Number(distanceKm) || 0,
        baseCharge: Number(baseCharge) || 0,
        additionalCharge: Number(extraCharge) || 0,
        status: newStatus,
        items: validItems,
      });
      notify(`Saved trip ${code}!`, 'success');
      setShowAdd(false);
      setDistanceKm('');
      setBaseCharge('');
      setExtraCharge('0');
      setGoods([{ itemName: '', quantity: '1', unit: 'kg' }]);
      await load();
    } catch (err) {
      notify(err instanceof Error ? err.message : 'Failed to save trip.', 'warning');
    } finally {
      setSaving(false);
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
          <p className="mt-1 text-sm text-ink-secondary dark:text-slate-300">{t('liveSupabase')}</p>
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
          {userRole === 'driver' && (
            <button
              type="button"
              onClick={() => setShowAdd(true)}
              className="inline-flex h-9 items-center gap-1.5 rounded-xl bg-gradient-to-r from-brand-blue to-brand-electric px-4 text-xs font-semibold text-white shadow-glow"
            >
              <Plus className="h-4 w-4" />
              {t('addTrip')}
            </button>
          )}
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

      {/* Driver-only New Trip Modal */}
      {showAdd && userRole === 'driver' && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/70 p-4 backdrop-blur-sm">
          <form onSubmit={handleSaveTrip} className="max-h-[90vh] w-full max-w-lg overflow-y-auto rounded-2xl border border-slate-200 bg-white p-6 shadow-2xl dark:border-slate-700 dark:bg-navy-surface">
            <h3 className="text-lg font-bold text-ink-primary dark:text-white">{t('addTrip')}</h3>
            <div className="mt-4 space-y-3">
              <input type="date" required value={tripDate} onChange={(e) => setTripDate(e.target.value)} className="w-full rounded-xl border border-slate-200 px-3 py-2 text-sm dark:border-slate-600 dark:bg-navy-deep dark:text-white" />
              <div className="grid grid-cols-1 gap-3 sm:grid-cols-2">
                <select required value={pickupId} onChange={(e) => setPickupId(e.target.value)} className="w-full rounded-xl border border-slate-200 px-3 py-2 text-sm dark:border-slate-600 dark:bg-navy-deep dark:text-white">
                  {companies.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
                </select>
                <select required value={destId} onChange={(e) => setDestId(e.target.value)} className="w-full rounded-xl border border-slate-200 px-3 py-2 text-sm dark:border-slate-600 dark:bg-navy-deep dark:text-white">
                  {companies.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
                </select>
              </div>
              <div className="space-y-2">
                <div className="flex items-center justify-between text-xs font-semibold">
                  <span className="text-ink-primary dark:text-white">Goods Items</span>
                  <button type="button" onClick={() => setGoods((g) => [...g, { itemName: '', quantity: '1', unit: 'kg' }])} className="text-brand-blue dark:text-brand-cyan">+ Add Item</button>
                </div>
                {goods.map((g, idx) => (
                  <div key={idx} className="flex gap-2">
                    <input type="text" placeholder="Item" value={g.itemName} onChange={(e) => setGoods((prev) => prev.map((x, i) => i === idx ? { ...x, itemName: e.target.value } : x))} className="flex-1 rounded-xl border border-slate-200 px-2.5 py-1.5 text-xs dark:border-slate-600 dark:bg-navy-deep dark:text-white" />
                    <input type="number" min="0.01" step="0.01" value={g.quantity} onChange={(e) => setGoods((prev) => prev.map((x, i) => i === idx ? { ...x, quantity: e.target.value } : x))} className="w-20 rounded-xl border border-slate-200 px-2 py-1.5 text-xs dark:border-slate-600 dark:bg-navy-deep dark:text-white" />
                    <select value={g.unit} onChange={(e) => setGoods((prev) => prev.map((x, i) => i === idx ? { ...x, unit: e.target.value } : x))} className="w-20 rounded-xl border border-slate-200 px-1.5 py-1.5 text-xs dark:border-slate-600 dark:bg-navy-deep dark:text-white">
                      <option value="kg">kg</option>
                      <option value="units">units</option>
                      <option value="boxes">boxes</option>
                      <option value="drums">drums</option>
                    </select>
                    {goods.length > 1 && (
                      <button type="button" onClick={() => setGoods((prev) => prev.filter((_, i) => i !== idx))} className="text-rose-500"><Trash2 className="h-4 w-4" /></button>
                    )}
                  </div>
                ))}
              </div>
              <div className="grid grid-cols-2 gap-3">
                <input type="number" min="0" step="0.1" required placeholder="Distance (km)" value={distanceKm} onChange={(e) => setDistanceKm(e.target.value)} className="rounded-xl border border-slate-200 px-3 py-2 text-sm dark:border-slate-600 dark:bg-navy-deep dark:text-white" />
                <select value={newStatus} onChange={(e) => setNewStatus(e.target.value as TripStatus)} className="rounded-xl border border-slate-200 px-3 py-2 text-sm dark:border-slate-600 dark:bg-navy-deep dark:text-white">
                  <option value="Completed">Completed</option>
                  <option value="In Progress">In Progress</option>
                  <option value="Planned">Planned</option>
                  <option value="Cancelled">Cancelled</option>
                </select>
              </div>
              <div className="grid grid-cols-2 gap-3">
                <input type="number" min="0" step="1" required placeholder="Base Charge (₹)" value={baseCharge} onChange={(e) => setBaseCharge(e.target.value)} className="rounded-xl border border-slate-200 px-3 py-2 text-sm dark:border-slate-600 dark:bg-navy-deep dark:text-white" />
                <input type="number" min="0" step="1" placeholder="Extra Charge (₹)" value={extraCharge} onChange={(e) => setExtraCharge(e.target.value)} className="rounded-xl border border-slate-200 px-3 py-2 text-sm dark:border-slate-600 dark:bg-navy-deep dark:text-white" />
              </div>
            </div>
            <div className="mt-5 flex justify-end gap-2">
              <button type="button" onClick={() => setShowAdd(false)} className="rounded-xl border border-slate-200 px-4 py-2 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:text-slate-100">{t('cancel')}</button>
              <button type="submit" disabled={saving} className="rounded-xl bg-brand-blue px-4 py-2 text-xs font-semibold text-white">{saving ? 'Saving...' : 'Save Trip'}</button>
            </div>
          </form>
        </div>
      )}
    </div>
  );
};
