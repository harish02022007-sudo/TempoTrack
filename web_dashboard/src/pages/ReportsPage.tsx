import React, { useEffect, useState } from 'react';
import { BarChart3, DatabaseBackup, Download, FileSpreadsheet, FileText, RefreshCw } from 'lucide-react';
import { Bar, BarChart, CartesianGrid, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts';
import { useApp } from '../context/AppContext';
import { EmptyState } from '../components/ui/EmptyState';
import {
  fetchLiveCompanies,
  fetchLiveExpenses,
  fetchLiveFuelRecords,
  fetchLivePayments,
  fetchLiveTrips,
} from '../services/liveDataService';
import type { Company, ExpenseRecord, FuelRecord, PaymentRecord, Trip } from '../types';
import { downloadCSV, downloadJSONBackup, printReportToPDF } from '../utils/exports';
import { formatINR } from '../utils/format';

export const ReportsPage: React.FC = () => {
  const { t, notify, theme } = useApp();
  const isDark = theme === 'dark';
  const gridStroke = isDark ? '#1E2D45' : '#E2E8F0';
  const tickColor = isDark ? '#CBD5E1' : '#64748B';
  const tooltipStyle = {
    borderRadius: '12px',
    border: `1px solid ${isDark ? '#334155' : '#E2E8F0'}`,
    backgroundColor: isDark ? '#111C2E' : '#FFFFFF',
    color: isDark ? '#F8FAFC' : '#172033',
    fontSize: '12px',
  };

  const [companies, setCompanies] = useState<Company[]>([]);
  const [trips, setTrips] = useState<Trip[]>([]);
  const [payments, setPayments] = useState<PaymentRecord[]>([]);
  const [fuelRecords, setFuelRecords] = useState<FuelRecord[]>([]);
  const [expenses, setExpenses] = useState<ExpenseRecord[]>([]);
  const [loading, setLoading] = useState(true);

  const load = async () => {
    setLoading(true);
    try {
      const [c, tr, p, f, e] = await Promise.all([
        fetchLiveCompanies(),
        fetchLiveTrips(),
        fetchLivePayments(),
        fetchLiveFuelRecords(),
        fetchLiveExpenses(),
      ]);
      setCompanies(c);
      setTrips(tr);
      setPayments(p);
      setFuelRecords(f);
      setExpenses(e);
    } catch (err) {
      notify(err instanceof Error ? err.message : 'Failed to load live reports.', 'warning');
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const completedRevenue = trips.filter((tr) => tr.status === 'Completed').reduce((s, tr) => s + tr.totalRevenue, 0);
  const cashCollected = payments.reduce((s, p) => s + p.amount, 0);
  const dieselPurchases = fuelRecords.reduce((s, f) => s + f.totalAmount, 0);
  const otherExpenses = expenses.reduce((s, e) => s + e.amount, 0);
  const operatingProfit = completedRevenue - (dieselPurchases + otherExpenses);

  const summaryBars = [
    { label: t('col_revenue'), amount: completedRevenue },
    { label: t('col_paid'), amount: cashCollected },
    { label: t('nav_fuel'), amount: dieselPurchases },
    { label: t('nav_expenses'), amount: otherExpenses },
    { label: t('kpi_monthProfit'), amount: operatingProfit },
  ];

  const handleExportCSV = (label: string) => {
    downloadCSV(
      `tempotrack-financial-summary-${new Date().toISOString().slice(0, 10)}.csv`,
      ['Metric', 'Amount (INR)'],
      summaryBars.map((row) => [row.label, row.amount])
    );
    notify(`${label} downloaded.`, 'success');
  };

  const handleManualBackup = () => {
    downloadJSONBackup(`tempotrack-backup-${new Date().toISOString().slice(0, 10)}.json`, {
      exportedAt: new Date().toISOString(),
      sourceMode: 'supabase',
      companies,
      trips,
      payments,
      fuelRecords,
      expenses,
    });
    notify('Manual JSON backup downloaded.', 'success');
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="flex items-center gap-2 text-2xl font-bold tracking-tight text-ink-primary dark:text-white">
            <BarChart3 className="h-6 w-6 text-brand-cyan" />
            {t('nav_reports')}
          </h1>
          <p className="mt-1 text-sm text-ink-secondary dark:text-slate-300">{t('accountingNotice')}</p>
        </div>

        <div className="flex flex-wrap gap-2">
          <button type="button" onClick={() => void load()} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
            <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
            {t('refresh')}
          </button>
          <button type="button" onClick={() => printReportToPDF()} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
            <FileText className="h-3.5 w-3.5 text-rose-500" />
            PDF / Print
          </button>
          <button type="button" onClick={() => handleExportCSV('CSV Report')} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
            <Download className="h-3.5 w-3.5 text-brand-blue dark:text-brand-cyan" />
            CSV
          </button>
          <button type="button" onClick={() => handleExportCSV('Excel CSV')} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
            <FileSpreadsheet className="h-3.5 w-3.5 text-emerald-500" />
            Excel
          </button>
          <button type="button" onClick={handleManualBackup} className="inline-flex h-9 items-center gap-1.5 rounded-xl bg-gradient-to-r from-brand-blue to-brand-electric px-3.5 text-xs font-semibold text-white shadow-glow">
            <DatabaseBackup className="h-3.5 w-3.5" />
            Backup JSON
          </button>
        </div>
      </div>

      <div className="grid grid-cols-1 gap-6 xl:grid-cols-2">
        <div className="rounded-2xl border border-slate-200/80 bg-white p-5 shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <h2 className="mb-4 text-base font-bold text-ink-primary dark:text-white">{t('chart_companyRev')}</h2>
          <div className="h-72">
            {companies.length === 0 ? (
              <EmptyState title={loading ? 'Loading...' : t('emptyTitle')} description={t('emptyDesc')} />
            ) : (
              <ResponsiveContainer width="100%" height="100%">
                <BarChart data={companies} layout="vertical" margin={{ left: 10, right: 20 }}>
                  <CartesianGrid strokeDasharray="3 3" stroke={gridStroke} horizontal={false} />
                  <XAxis type="number" tick={{ fontSize: 11, fill: tickColor }} tickFormatter={(v: number) => `₹${Math.round(v / 1000)}k`} />
                  <YAxis type="category" dataKey="name" width={150} tick={{ fontSize: 11, fill: tickColor }} />
                  <Tooltip formatter={(value: number) => formatINR(value)} contentStyle={tooltipStyle} itemStyle={{ color: isDark ? '#F8FAFC' : '#172033' }} />
                  <Bar dataKey="totalRevenue" name={t('col_revenue')} fill="#2563EB" radius={[0, 8, 8, 0]} />
                </BarChart>
              </ResponsiveContainer>
            )}
          </div>
        </div>

        <div className="rounded-2xl border border-slate-200/80 bg-white p-5 shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <h2 className="mb-4 text-base font-bold text-ink-primary dark:text-white">{t('chart_revExp')}</h2>
          <div className="h-72">
            <ResponsiveContainer width="100%" height="100%">
              <BarChart data={summaryBars}>
                <CartesianGrid strokeDasharray="3 3" stroke={gridStroke} vertical={false} />
                <XAxis dataKey="label" tick={{ fontSize: 11, fill: tickColor }} />
                <YAxis tick={{ fontSize: 11, fill: tickColor }} tickFormatter={(v: number) => `₹${Math.round(v / 1000)}k`} />
                <Tooltip formatter={(value: number) => formatINR(value)} contentStyle={tooltipStyle} itemStyle={{ color: isDark ? '#F8FAFC' : '#172033' }} />
                <Bar dataKey="amount" name={t('col_amount')} fill="#14B8A6" radius={[6, 6, 0, 0]} />
              </BarChart>
            </ResponsiveContainer>
          </div>
        </div>
      </div>
    </div>
  );
};
