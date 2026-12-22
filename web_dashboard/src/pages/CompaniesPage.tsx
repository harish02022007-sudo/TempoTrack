import React, { useEffect, useMemo, useState } from 'react';
import { Building2, MapPin, Phone, RefreshCw } from 'lucide-react';
import { useApp } from '../context/AppContext';
import { EmptyState } from '../components/ui/EmptyState';
import { fetchLiveCompanies } from '../services/liveDataService';
import type { Company } from '../types';
import { formatINR } from '../utils/format';

export const CompaniesPage: React.FC = () => {
  const { t, searchQuery, setSearchQuery } = useApp();
  const [companies, setCompanies] = useState<Company[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = async () => {
    setLoading(true);
    setError(null);
    try {
      setCompanies(await fetchLiveCompanies());
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Failed to load live companies.');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const filtered = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    if (!q) return companies;
    return companies.filter(
      (c) =>
        c.name.toLowerCase().includes(q) ||
        c.location.toLowerCase().includes(q) ||
        c.contactPerson.toLowerCase().includes(q)
    );
  }, [companies, searchQuery]);

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="flex items-center gap-2 text-2xl font-bold tracking-tight text-ink-primary dark:text-white">
            <Building2 className="h-6 w-6 text-brand-cyan" />
            {t('nav_companies')}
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

      {filtered.length === 0 ? (
        <EmptyState
          title={loading ? 'Loading companies...' : t('emptyTitle')}
          description={t('emptyDesc')}
          actionLabel={searchQuery ? t('all') : undefined}
          onAction={() => setSearchQuery('')}
        />
      ) : (
        <div className="grid grid-cols-1 gap-4 md:grid-cols-2 xl:grid-cols-3">
          {filtered.map((company) => (
            <div key={company.id} className="rounded-2xl border border-slate-200/80 bg-white p-5 shadow-soft dark:border-navy-border dark:bg-navy-surface">
              <div className="flex items-start justify-between gap-3">
                <div>
                  <h3 className="text-base font-bold text-ink-primary dark:text-white">{company.name}</h3>
                  <p className="mt-1 flex items-center gap-1 text-xs text-ink-secondary dark:text-slate-300">
                    <MapPin className="h-3.5 w-3.5 text-brand-cyan" />
                    {company.location}
                  </p>
                </div>
                <span className="rounded-lg bg-blue-50 px-2.5 py-1 text-xs font-bold text-brand-blue dark:bg-blue-500/20 dark:text-blue-200">
                  {company.totalTrips} {t('col_trips')}
                </span>
              </div>
              <div className="mt-3 flex items-center gap-2 text-xs text-ink-secondary dark:text-slate-200">
                <Phone className="h-3.5 w-3.5" />
                <span>{company.contactPerson} • {company.phone}</span>
              </div>
              <div className="mt-4 grid grid-cols-3 gap-2 border-t border-slate-100 pt-4 text-xs dark:border-navy-border">
                <div>
                  <p className="text-ink-secondary dark:text-slate-300">{t('col_revenue')}</p>
                  <p className="tabular-nums mt-0.5 font-bold text-ink-primary dark:text-white">{formatINR(company.totalRevenue)}</p>
                </div>
                <div>
                  <p className="text-ink-secondary dark:text-slate-300">{t('col_paid')}</p>
                  <p className="tabular-nums mt-0.5 font-bold text-emerald-600 dark:text-emerald-400">{formatINR(company.totalPaid)}</p>
                </div>
                <div>
                  <p className="text-ink-secondary dark:text-slate-300">{t('col_balance')}</p>
                  <p className={`tabular-nums mt-0.5 font-bold ${company.pendingBalance > 0 ? 'text-rose-600 dark:text-rose-400' : 'text-emerald-600 dark:text-emerald-400'}`}>{formatINR(company.pendingBalance)}</p>
                </div>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  );
};
