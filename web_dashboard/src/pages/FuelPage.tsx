import React, { useEffect, useState } from 'react';
import { Fuel, RefreshCw } from 'lucide-react';
import { useApp } from '../context/AppContext';
import { EmptyState } from '../components/ui/EmptyState';
import { KpiCard } from '../components/ui/KpiCard';
import { fetchLiveFuelRecords } from '../services/liveDataService';
import type { FuelRecord } from '../types';
import { formatDate, formatINR, formatNumber } from '../utils/format';

export const FuelPage: React.FC = () => {
  const { t } = useApp();
  const [records, setRecords] = useState<FuelRecord[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = async () => {
    setLoading(true);
    setError(null);
    try {
      setRecords(await fetchLiveFuelRecords());
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to load live fuel records.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const totalLitres = records.reduce((s, r) => s + r.litres, 0);
  const totalCost = records.reduce((s, r) => s + r.totalAmount, 0);
  const avgPrice = totalLitres > 0 ? totalCost / totalLitres : 0;

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="flex items-center gap-2 text-2xl font-bold tracking-tight text-ink-primary dark:text-white">
            <Fuel className="h-6 w-6 text-brand-blue" />
            {t('nav_fuel')}
          </h1>
          <p className="mt-1 text-sm text-ink-secondary dark:text-slate-300">{t('fuelNotice')}</p>
        </div>
        <button type="button" onClick={() => void load()} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
          <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
          {t('refresh')}
        </button>
      </div>

      {error && (
        <div className="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-xs font-medium text-rose-700 dark:border-rose-500/40 dark:bg-rose-500/15 dark:text-rose-200">
          {error}
        </div>
      )}

      <div className="grid grid-cols-1 gap-4 sm:grid-cols-3">
        <KpiCard title={t('col_litres')} value={`${totalLitres.toFixed(1)} L`} icon={Fuel} accent="blue" subtitle={`${records.length} records`} />
        <KpiCard title={t('col_amount')} value={formatINR(totalCost)} icon={Fuel} accent="amber" subtitle={t('nav_fuel')} />
        <KpiCard title={t('col_price')} value={`₹${avgPrice.toFixed(2)}`} icon={Fuel} accent="cyan" subtitle="Weighted avg" />
      </div>

      {records.length === 0 ? (
        <EmptyState title={loading ? 'Loading fuel records...' : t('emptyTitle')} description={t('emptyDesc')} />
      ) : (
        <div className="overflow-hidden rounded-2xl border border-slate-200/80 bg-white shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <div className="overflow-x-auto">
            <table className="w-full min-w-[680px] text-left text-sm">
              <thead className="bg-slate-50 text-[11px] font-semibold uppercase tracking-wider text-ink-secondary dark:bg-navy-deep/70 dark:text-slate-300">
                <tr>
                  <th className="px-5 py-3.5">{t('col_date')}</th>
                  <th className="px-4 py-3.5">{t('col_station')}</th>
                  <th className="px-4 py-3.5 text-right">{t('col_litres')}</th>
                  <th className="px-4 py-3.5 text-right">{t('col_price')}</th>
                  <th className="px-4 py-3.5 text-right">Odometer</th>
                  <th className="px-5 py-3.5 text-right">{t('col_amount')}</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                {records.map((f) => (
                  <tr key={f.id} className="hover:bg-slate-50/70 dark:hover:bg-white/[0.03]">
                    <td className="px-5 py-3.5 text-ink-secondary dark:text-slate-200">{formatDate(f.purchaseDate)}</td>
                    <td className="px-4 py-3.5 font-medium text-ink-primary dark:text-white">{f.station}</td>
                    <td className="tabular-nums px-4 py-3.5 text-right text-ink-primary dark:text-slate-100">{f.litres} L</td>
                    <td className="tabular-nums px-4 py-3.5 text-right text-ink-primary dark:text-slate-100">₹{f.pricePerLitre.toFixed(2)}</td>
                    <td className="tabular-nums px-4 py-3.5 text-right text-ink-secondary dark:text-slate-300">{f.odometerReading > 0 ? `${formatNumber(f.odometerReading)} km` : '—'}</td>
                    <td className="tabular-nums px-5 py-3.5 text-right font-bold text-ink-primary dark:text-white">{formatINR(f.totalAmount)}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}
    </div>
  );
};
