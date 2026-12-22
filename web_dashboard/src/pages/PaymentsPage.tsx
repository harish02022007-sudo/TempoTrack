import React, { useEffect, useState } from 'react';
import { CreditCard, RefreshCw } from 'lucide-react';
import { useApp } from '../context/AppContext';
import { EmptyState } from '../components/ui/EmptyState';
import { KpiCard } from '../components/ui/KpiCard';
import { fetchLivePayments } from '../services/liveDataService';
import type { PaymentRecord } from '../types';
import { formatDate, formatINR } from '../utils/format';

export const PaymentsPage: React.FC = () => {
  const { t } = useApp();
  const [payments, setPayments] = useState<PaymentRecord[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = async () => {
    setLoading(true);
    setError(null);
    try {
      setPayments(await fetchLivePayments());
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to load live payments.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const collected = payments.reduce((s, p) => s + p.amount, 0);

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="flex items-center gap-2 text-2xl font-bold tracking-tight text-ink-primary dark:text-white">
            <CreditCard className="h-6 w-6 text-brand-teal" />
            {t('nav_payments')}
          </h1>
          <p className="mt-1 text-sm text-ink-secondary dark:text-slate-300">{t('liveSupabase')}</p>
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

      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2">
        <KpiCard title={t('col_paid')} value={formatINR(collected)} icon={CreditCard} accent="emerald" subtitle={`${payments.length} records`} />
        <KpiCard title={t('col_method')} value="Cash / UPI / Bank" icon={CreditCard} accent="cyan" subtitle={t('liveSupabase')} />
      </div>

      {payments.length === 0 ? (
        <EmptyState title={loading ? 'Loading payments...' : t('emptyTitle')} description={t('emptyDesc')} />
      ) : (
        <div className="overflow-hidden rounded-2xl border border-slate-200/80 bg-white shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <div className="overflow-x-auto">
            <table className="w-full min-w-[680px] text-left text-sm">
              <thead className="bg-slate-50 text-[11px] font-semibold uppercase tracking-wider text-ink-secondary dark:bg-navy-deep/70 dark:text-slate-300">
                <tr>
                  <th className="px-5 py-3.5">{t('col_date')}</th>
                  <th className="px-4 py-3.5">{t('col_tripId')}</th>
                  <th className="px-4 py-3.5">{t('col_company')}</th>
                  <th className="px-4 py-3.5">{t('col_method')}</th>
                  <th className="px-4 py-3.5">Ref</th>
                  <th className="px-5 py-3.5 text-right">{t('col_amount')}</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                {payments.map((p) => (
                  <tr key={p.id} className="hover:bg-slate-50/70 dark:hover:bg-white/[0.03]">
                    <td className="px-5 py-3.5 text-ink-secondary dark:text-slate-200">{formatDate(p.paymentDate)}</td>
                    <td className="px-4 py-3.5 font-semibold text-ink-primary dark:text-white">{p.tripCode}</td>
                    <td className="px-4 py-3.5 text-ink-primary dark:text-slate-100">{p.companyName}</td>
                    <td className="px-4 py-3.5">
                      <span className="rounded-md bg-teal-50 px-2 py-0.5 text-xs font-semibold text-teal-700 dark:bg-teal-500/20 dark:text-teal-200">{p.method}</span>
                    </td>
                    <td className="px-4 py-3.5 text-xs text-ink-secondary dark:text-slate-300">{p.referenceNo ?? '—'}</td>
                    <td className="tabular-nums px-5 py-3.5 text-right font-bold text-emerald-600 dark:text-emerald-400">{formatINR(p.amount)}</td>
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
