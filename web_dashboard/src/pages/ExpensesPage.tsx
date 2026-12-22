import React, { useEffect, useState } from 'react';
import { RefreshCw, Wrench } from 'lucide-react';
import { useApp } from '../context/AppContext';
import { EmptyState } from '../components/ui/EmptyState';
import { fetchLiveExpenses } from '../services/liveDataService';
import type { ExpenseRecord } from '../types';
import { formatDate, formatINR } from '../utils/format';

export const ExpensesPage: React.FC = () => {
  const { t } = useApp();
  const [expenses, setExpenses] = useState<ExpenseRecord[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = async () => {
    setLoading(true);
    setError(null);
    try {
      setExpenses(await fetchLiveExpenses());
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to load live expenses.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="flex items-center gap-2 text-2xl font-bold tracking-tight text-ink-primary dark:text-white">
            <Wrench className="h-6 w-6 text-amber-500" />
            {t('nav_expenses')}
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

      {expenses.length === 0 ? (
        <EmptyState title={loading ? 'Loading expenses...' : t('emptyTitle')} description={t('emptyDesc')} />
      ) : (
        <div className="overflow-hidden rounded-2xl border border-slate-200/80 bg-white shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <div className="overflow-x-auto">
            <table className="w-full min-w-[680px] text-left text-sm">
              <thead className="bg-slate-50 text-[11px] font-semibold uppercase tracking-wider text-ink-secondary dark:bg-navy-deep/70 dark:text-slate-300">
                <tr>
                  <th className="px-5 py-3.5">{t('col_date')}</th>
                  <th className="px-4 py-3.5">{t('col_category')}</th>
                  <th className="px-4 py-3.5">{t('col_description')}</th>
                  <th className="px-4 py-3.5">{t('col_vendor')}</th>
                  <th className="px-4 py-3.5">{t('col_method')}</th>
                  <th className="px-5 py-3.5 text-right">{t('col_amount')}</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                {expenses.map((e) => (
                  <tr key={e.id} className="hover:bg-slate-50/70 dark:hover:bg-white/[0.03]">
                    <td className="px-5 py-3.5 text-ink-secondary dark:text-slate-200">{formatDate(e.expenseDate)}</td>
                    <td className="px-4 py-3.5">
                      <span className="rounded-md bg-amber-50 px-2 py-0.5 text-xs font-semibold text-amber-700 dark:bg-amber-500/20 dark:text-amber-200">{e.category}</span>
                    </td>
                    <td className="px-4 py-3.5 font-medium text-ink-primary dark:text-white">{e.description}</td>
                    <td className="px-4 py-3.5 text-ink-secondary dark:text-slate-200">{e.vendor}</td>
                    <td className="px-4 py-3.5 text-xs text-ink-secondary dark:text-slate-300">{e.paymentMethod}</td>
                    <td className="tabular-nums px-5 py-3.5 text-right font-bold text-ink-primary dark:text-white">{formatINR(e.amount)}</td>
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
