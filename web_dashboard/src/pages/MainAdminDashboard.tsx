import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  Activity,
  Building2,
  Download,
  History,
  RefreshCw,
  ShieldCheck,
  Truck,
  UserCheck,
  UserCog,
  Users,
} from 'lucide-react';
import {
  Bar,
  BarChart,
  CartesianGrid,
  Cell,
  Pie,
  PieChart,
  ResponsiveContainer,
  Tooltip,
  XAxis,
  YAxis,
} from 'recharts';
import { useApp } from '../context/AppContext';
import { KpiCard } from '../components/ui/KpiCard';
import { EmptyState } from '../components/ui/EmptyState';
import {
  adminSetDriverStatus,
  fetchPlatformOverview,
  fetchV1AdminOverview,
  type PlatformOverviewData,
  type V1AdminOverview,
} from '../services/mainAdminService';
import type { UserRole } from '../types';
import { downloadCSV } from '../utils/exports';
import { formatINR } from '../utils/format';

type AdminTab = 'overview' | 'businesses' | 'users' | 'sessions' | 'audit';

const ROLE_COLORS: Record<UserRole, string> = {
  main_admin: '#2563EB',
  driver: '#14B8A6',
};

export const MainAdminDashboard: React.FC = () => {
  const { theme, notify, searchQuery, t } = useApp();
  const isDark = theme === 'dark';

  const [tab, setTab] = useState<AdminTab>('overview');
  const [bizFilter, setBizFilter] = useState<'all' | 'company' | 'independent'>('all');
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);
  const [data, setData] = useState<PlatformOverviewData>({
    businesses: [],
    users: [],
    vehiclesCount: 0,
    auditLogs: [],
    sessions: [],
    fetchedAt: new Date(),
  });
  const [agg, setAgg] = useState<V1AdminOverview | null>(null);

  // Audited confirmation modal for Suspend / Reactivate
  const [pendingStatusUser, setPendingStatusUser] = useState<{ id: string; name: string; nextActive: boolean } | null>(null);
  const [reason, setReason] = useState('');
  const [updatingStatus, setUpdatingStatus] = useState(false);

  const loadData = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const now = new Date();
      const start = `${now.getFullYear()}-01-01`;
      const end = `${now.getFullYear()}-12-31`;
      const [live, liveAgg] = await Promise.all([
        fetchPlatformOverview(),
        fetchV1AdminOverview(start, end).catch(() => null),
      ]);
      setData(live);
      setAgg(liveAgg);
    } catch (err) {
      const msg =
        err instanceof Error
          ? err.message
          : typeof err === 'object' && err !== null && 'message' in err
          ? String((err as { message: unknown }).message)
          : 'Failed to load live platform data.';
      setError(msg);
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadData();
  }, [loadData]);

  const stats = useMemo(() => {
    const drivers = data.users.filter((u) => u.platformRole === 'driver').length;
    const admins = data.users.filter((u) => u.platformRole === 'main_admin').length;
    const activeUsers = data.users.filter((u) => u.isActive).length;
    return { drivers, admins, activeUsers, inactiveUsers: data.users.length - activeUsers };
  }, [data]);

  const roleChartData = [
    { name: t('role_main_admin'), value: stats.admins, color: ROLE_COLORS.main_admin },
    { name: t('role_driver'), value: stats.drivers, color: ROLE_COLORS.driver },
  ].filter((d) => d.value > 0);

  const q = searchQuery.trim().toLowerCase();
  const filteredBusinesses = data.businesses.filter((b) => {
    if (bizFilter !== 'all' && b.businessType !== bizFilter) return false;
    if (!q) return true;
    return b.name.toLowerCase().includes(q) || b.location.toLowerCase().includes(q);
  });

  const filteredUsers = data.users.filter((u) => {
    if (!q) return true;
    return (
      u.fullName.toLowerCase().includes(q) ||
      u.phone.toLowerCase().includes(q) ||
      u.id.toLowerCase().includes(q)
    );
  });

  const confirmStatusChange = async () => {
    if (!pendingStatusUser) return;
    setUpdatingStatus(true);
    try {
      await adminSetDriverStatus(pendingStatusUser.id, pendingStatusUser.nextActive, reason);
      notify(
        pendingStatusUser.nextActive
          ? `${pendingStatusUser.name} reactivated & audited.`
          : `${pendingStatusUser.name} suspended & audited.`,
        'success'
      );
      setPendingStatusUser(null);
      setReason('');
      await loadData();
    } catch (err) {
      notify(err instanceof Error ? err.message : 'Failed to update driver status.', 'warning');
    } finally {
      setUpdatingStatus(false);
    }
  };

  const handleExportAuditCSV = () => {
    downloadCSV(
      `tempotrack-audit-logs-${new Date().toISOString().slice(0, 10)}.csv`,
      ['Timestamp', 'Action', 'Entity', 'Entity ID', 'Summary'],
      data.auditLogs.map((a) => [a.createdAt, a.action, a.entityType, a.entityId, a.summary])
    );
    notify(`Exported ${data.auditLogs.length} audit log(s).`, 'success');
  };

  const gridStroke = isDark ? '#1E2D45' : '#E2E8F0';
  const tickColor = isDark ? '#CBD5E1' : '#64748B';
  const tooltipStyle = {
    borderRadius: '12px',
    border: `1px solid ${isDark ? '#334155' : '#E2E8F0'}`,
    backgroundColor: isDark ? '#111C2E' : '#FFFFFF',
    color: isDark ? '#F8FAFC' : '#172033',
    fontSize: '12px',
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <div className="flex items-center gap-2">
            <ShieldCheck className="h-6 w-6 shrink-0 text-brand-blue" />
            <h1 className="text-2xl font-bold tracking-tight text-ink-primary dark:text-white">
              {t('ma_title')}
            </h1>
          </div>
          <p className="mt-1 text-sm text-ink-secondary dark:text-slate-300">
            {t('ma_subtitle_live')} •{' '}
            {data.fetchedAt.toLocaleTimeString('en-IN', { hour: '2-digit', minute: '2-digit' })}
          </p>
        </div>

        <div className="flex flex-wrap gap-2">
          <button
            type="button"
            onClick={() => void loadData()}
            className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary hover:border-brand-blue/40 dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100"
          >
            <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
            {t('refresh')}
          </button>
          <span className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-amber-200 bg-amber-50 px-3 text-[11px] font-semibold text-amber-800 dark:border-amber-500/30 dark:bg-amber-500/15 dark:text-amber-200">
            <ShieldCheck className="h-3.5 w-3.5" />
            Read-only on driver records
          </span>
        </div>
      </div>

      {error && (
        <div className="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-xs font-medium text-rose-700 dark:border-rose-500/40 dark:bg-rose-500/15 dark:text-rose-200">
          {error}
        </div>
      )}

      {/* Database-side aggregate KPI grid */}
      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <KpiCard
          title={t('ma_kpi_drivers')}
          value={String(agg ? agg.totalDrivers : stats.drivers)}
          icon={Users}
          accent="cyan"
          subtitle={agg ? `${agg.activeDrivers} ${t('active')} / ${agg.inactiveDrivers} suspended` : `${stats.activeUsers} ${t('active')}`}
        />
        <KpiCard
          title={t('ma_kpi_vehicles')}
          value={String(agg ? agg.totalVehicles : data.vehiclesCount)}
          icon={Truck}
          accent="emerald"
          subtitle={t('ma_kpi_vehiclesSub')}
        />
        <KpiCard
          title={t('nav_trips')}
          value={String(agg ? agg.completedTrips : 0)}
          icon={Activity}
          accent="blue"
          subtitle={agg ? `${agg.totalTrips} total • ${agg.totalDistanceKm.toFixed(0)} km` : 'DB aggregate RPC'}
        />
        <KpiCard
          title="Driver-Reported Revenue"
          value={formatINR(agg ? agg.revenueEarned : 0)}
          icon={Building2}
          accent="teal"
          subtitle="User data — NOT TempoTrack income"
        />
      </div>

      <div className="grid grid-cols-1 gap-4 sm:grid-cols-2 xl:grid-cols-4">
        <KpiCard title={t('col_paid')} value={formatINR(agg ? agg.cashCollected : 0)} icon={UserCheck} accent="emerald" subtitle="Cash collected (YTD)" />
        <KpiCard title={t('kpi_pendingPayments')} value={formatINR(agg ? agg.outstandingPayments : 0)} icon={History} accent="rose" subtitle="Outstanding balance" />
        <KpiCard title={t('nav_expenses')} value={formatINR(agg ? agg.totalExpenses : 0)} icon={UserCog} accent="amber" subtitle={agg ? `Diesel ${formatINR(agg.dieselPurchases)}` : 'Diesel + maint + other'} />
        <KpiCard title={t('kpi_monthProfit')} value={formatINR(agg ? agg.operatingProfit : 0)} icon={ShieldCheck} accent="blue" subtitle="Driver-reported profit" />
      </div>

      {/* Tabs */}
      <div className="flex flex-wrap gap-2 border-b border-slate-200 pb-3 dark:border-navy-border">
        {([
          { id: 'overview', label: t('ma_tab_overview') },
          { id: 'businesses', label: `Workspaces (${data.businesses.length})` },
          { id: 'users', label: `Drivers & Admin (${data.users.length})` },
          { id: 'sessions', label: `${t('ma_tab_sessions')} (${data.sessions.length})` },
          { id: 'audit', label: `${t('ma_tab_audit')} (${data.auditLogs.length})` },
        ] as const).map((item) => (
          <button
            key={item.id}
            type="button"
            onClick={() => setTab(item.id)}
            className={`rounded-xl px-3.5 py-2 text-xs font-semibold transition ${
              tab === item.id
                ? 'bg-brand-blue text-white shadow-sm'
                : 'border border-slate-200 bg-white text-ink-secondary hover:text-brand-blue dark:border-navy-border dark:bg-navy-surface dark:text-slate-200 dark:hover:text-white'
            }`}
          >
            {item.label}
          </button>
        ))}
      </div>

      {tab === 'overview' && (
        <div className="grid grid-cols-1 gap-6 xl:grid-cols-3">
          <div className="rounded-2xl border border-slate-200/80 bg-white p-5 shadow-soft dark:border-navy-border dark:bg-navy-surface xl:col-span-2">
            <h2 className="text-base font-bold text-ink-primary dark:text-white">
              Driver-Reported Transport Revenue (Platform-Monitored)
            </h2>
            <p className="mt-0.5 text-xs text-ink-secondary dark:text-slate-300">
              Platform-monitored user data — NOT TempoTrack company income.
            </p>
            <div className="mt-4 h-72">
              {data.businesses.length === 0 ? (
                <EmptyState title={t('emptyTitle')} description={t('emptyDesc')} />
              ) : (
                <ResponsiveContainer width="100%" height="100%">
                  <BarChart data={data.businesses} margin={{ top: 10, right: 16, left: 0, bottom: 0 }}>
                    <CartesianGrid strokeDasharray="3 3" stroke={gridStroke} vertical={false} />
                    <XAxis dataKey="name" tick={{ fontSize: 11, fill: tickColor }} axisLine={false} tickLine={false} />
                    <YAxis tick={{ fontSize: 11, fill: tickColor }} axisLine={false} tickLine={false} tickFormatter={(v: number) => `₹${Math.round(v / 1000)}k`} />
                    <Tooltip formatter={(value: number) => formatINR(value)} contentStyle={tooltipStyle} itemStyle={{ color: isDark ? '#F8FAFC' : '#172033' }} />
                    <Bar dataKey="tripRevenue" name={t('col_revenue')} fill="#2563EB" radius={[8, 8, 0, 0]} />
                  </BarChart>
                </ResponsiveContainer>
              )}
            </div>
          </div>

          <div className="rounded-2xl border border-slate-200/80 bg-white p-5 shadow-soft dark:border-navy-border dark:bg-navy-surface">
            <h2 className="text-base font-bold text-ink-primary dark:text-white">{t('ma_chart_roleTitle')}</h2>
            <p className="mt-0.5 text-xs text-ink-secondary dark:text-slate-300">V1 Two-Role Distribution</p>
            <div className="mt-2 h-52">
              {roleChartData.length === 0 ? (
                <EmptyState title={t('emptyTitle')} description={t('emptyDesc')} />
              ) : (
                <ResponsiveContainer width="100%" height="100%">
                  <PieChart>
                    <Pie data={roleChartData} dataKey="value" nameKey="name" cx="50%" cy="50%" innerRadius={48} outerRadius={74} paddingAngle={3} stroke={isDark ? '#111C2E' : '#FFFFFF'} strokeWidth={2}>
                      {roleChartData.map((entry) => (
                        <Cell key={entry.name} fill={entry.color} />
                      ))}
                    </Pie>
                    <Tooltip contentStyle={tooltipStyle} itemStyle={{ color: isDark ? '#F8FAFC' : '#172033' }} />
                  </PieChart>
                </ResponsiveContainer>
              )}
            </div>
            <div className="space-y-1.5 text-xs">
              {roleChartData.map((entry) => (
                <div key={entry.name} className="flex items-center justify-between">
                  <span className="flex items-center gap-2 text-ink-secondary dark:text-slate-200">
                    <span className="h-2.5 w-2.5 rounded-full" style={{ backgroundColor: entry.color }} />
                    {entry.name}
                  </span>
                  <span className="font-bold text-ink-primary dark:text-white">{entry.value}</span>
                </div>
              ))}
            </div>
          </div>
        </div>
      )}

      {tab === 'businesses' && (
        <div className="space-y-4">
          <div className="flex flex-wrap gap-2">
            {([
              { id: 'all', label: t('all') },
              { id: 'company', label: t('ma_filter_company') },
              { id: 'independent', label: t('ma_filter_indep') },
            ] as const).map((f) => (
              <button key={f.id} type="button" onClick={() => setBizFilter(f.id)} className={`rounded-full px-3 py-1 text-xs font-semibold ${bizFilter === f.id ? 'bg-brand-blue text-white' : 'border border-slate-200 bg-white text-ink-secondary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-200'}`}>
                {f.label}
              </button>
            ))}
          </div>

          <div className="overflow-hidden rounded-2xl border border-slate-200/80 bg-white shadow-soft dark:border-navy-border dark:bg-navy-surface">
            <div className="overflow-x-auto">
              <table className="w-full min-w-[680px] text-left text-sm">
                <thead className="bg-slate-50 text-[11px] font-semibold uppercase tracking-wider text-ink-secondary dark:bg-navy-deep/70 dark:text-slate-300">
                  <tr>
                    <th className="px-5 py-3">{t('ma_col_workspace')}</th>
                    <th className="px-4 py-3">{t('ma_col_vehicles')}</th>
                    <th className="px-4 py-3">{t('ma_col_members')}</th>
                    <th className="px-4 py-3 text-right">{t('col_revenue')}</th>
                    <th className="px-4 py-3">{t('col_status')}</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                  {filteredBusinesses.map((b) => (
                    <tr key={b.id}>
                      <td className="px-5 py-3.5">
                        <p className="font-semibold text-ink-primary dark:text-white">{b.name}</p>
                        <p className="text-xs text-ink-secondary dark:text-slate-300">{b.location}</p>
                      </td>
                      <td className="tabular-nums px-4 py-3.5">{b.vehicleCount}</td>
                      <td className="tabular-nums px-4 py-3.5">{b.memberCount}</td>
                      <td className="tabular-nums px-4 py-3.5 text-right font-semibold">{formatINR(b.tripRevenue)}</td>
                      <td className="px-4 py-3.5">
                        <span className={`text-xs font-semibold ${b.isActive ? 'text-emerald-600 dark:text-emerald-400' : 'text-rose-600 dark:text-rose-400'}`}>
                          {b.isActive ? t('active') : t('inactive')}
                        </span>
                      </td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          </div>
        </div>
      )}

      {tab === 'users' && (
        <div className="overflow-hidden rounded-2xl border border-slate-200/80 bg-white shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <div className="overflow-x-auto">
            <table className="w-full min-w-[740px] text-left text-sm">
              <thead className="bg-slate-50 text-[11px] font-semibold uppercase tracking-wider text-ink-secondary dark:bg-navy-deep/70 dark:text-slate-300">
                <tr>
                  <th className="px-5 py-3">{t('ma_col_user')}</th>
                  <th className="px-4 py-3">Role (Read-only)</th>
                  <th className="px-4 py-3">{t('col_status')}</th>
                  <th className="px-4 py-3 text-right">{t('ma_col_action')}</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                {filteredUsers.map((u) => (
                  <tr key={u.id}>
                    <td className="px-5 py-3.5">
                      <p className="font-semibold text-ink-primary dark:text-white">{u.fullName}</p>
                      <p className="text-xs text-ink-secondary dark:text-slate-300">{u.phone || t('ma_noPhone')}</p>
                    </td>
                    <td className="px-4 py-3.5">
                      <span className={`rounded-full px-2.5 py-0.5 text-xs font-semibold ${
                        u.platformRole === 'main_admin'
                          ? 'bg-blue-50 text-blue-700 dark:bg-blue-500/20 dark:text-blue-200'
                          : 'bg-teal-50 text-teal-700 dark:bg-teal-500/20 dark:text-teal-200'
                      }`}>
                        {t(`role_${u.platformRole}`)}
                      </span>
                    </td>
                    <td className="px-4 py-3.5">
                      <span className={`text-xs font-semibold ${u.isActive ? 'text-emerald-600 dark:text-emerald-400' : 'text-rose-600 dark:text-rose-400'}`}>
                        {u.isActive ? t('active') : 'Suspended'}
                      </span>
                    </td>
                    <td className="px-4 py-3.5 text-right">
                      {u.platformRole === 'driver' && (
                        <button
                          type="button"
                          onClick={() => {
                            setReason('');
                            setPendingStatusUser({ id: u.id, name: u.fullName, nextActive: !u.isActive });
                          }}
                          className="rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-semibold text-ink-primary hover:border-brand-blue dark:border-slate-600 dark:text-slate-100"
                        >
                          {u.isActive ? 'Suspend' : 'Reactivate'}
                        </button>
                      )}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {tab === 'sessions' && (
        <div className="overflow-hidden rounded-2xl border border-slate-200/80 bg-white shadow-soft dark:border-navy-border dark:bg-navy-surface">
          {data.sessions.length === 0 ? (
            <div className="p-6"><EmptyState title={t('emptyTitle')} description={t('ma_kpi_sessionsSub')} /></div>
          ) : (
            <div className="overflow-x-auto">
              <table className="w-full min-w-[600px] text-left text-sm">
                <thead className="bg-slate-50 text-[11px] font-semibold uppercase tracking-wider text-ink-secondary dark:bg-navy-deep/70 dark:text-slate-300">
                  <tr>
                    <th className="px-5 py-3">{t('ma_col_user')}</th>
                    <th className="px-4 py-3">{t('ma_col_client')}</th>
                    <th className="px-4 py-3">{t('ma_col_loginTime')}</th>
                    <th className="px-4 py-3">{t('col_status')}</th>
                  </tr>
                </thead>
                <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                  {data.sessions.map((s) => (
                    <tr key={s.id}>
                      <td className="px-5 py-3.5 font-semibold">{s.userName}</td>
                      <td className="px-4 py-3.5 text-xs">{s.userAgent}</td>
                      <td className="px-4 py-3.5 text-xs">{new Date(s.loginAt).toLocaleString('en-IN')}</td>
                      <td className="px-4 py-3.5 text-xs font-semibold">{s.isActive ? t('active') : t('ma_signedOut')}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </div>
      )}

      {tab === 'audit' && (
        <div className="space-y-3">
          <div className="flex justify-end">
            <button type="button" onClick={handleExportAuditCSV} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
              <Download className="h-3.5 w-3.5 text-brand-blue" />
              {t('ma_exportAudit')}
            </button>
          </div>
          <div className="overflow-hidden rounded-2xl border border-slate-200/80 bg-white shadow-soft dark:border-navy-border dark:bg-navy-surface">
            {data.auditLogs.length === 0 ? (
              <div className="p-6"><EmptyState title={t('emptyTitle')} description={t('ma_kpi_auditSub')} /></div>
            ) : (
              <div className="overflow-x-auto">
                <table className="w-full min-w-[700px] text-left text-sm">
                  <thead className="bg-slate-50 text-[11px] font-semibold uppercase tracking-wider text-ink-secondary dark:bg-navy-deep/70 dark:text-slate-300">
                    <tr>
                      <th className="px-5 py-3">{t('ma_col_time')}</th>
                      <th className="px-4 py-3">{t('ma_col_action')}</th>
                      <th className="px-4 py-3">{t('ma_col_entity')}</th>
                      <th className="px-4 py-3">{t('ma_col_details')}</th>
                    </tr>
                  </thead>
                  <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                    {data.auditLogs.map((a) => (
                      <tr key={a.id}>
                        <td className="whitespace-nowrap px-5 py-3 text-xs">{new Date(a.createdAt).toLocaleString('en-IN')}</td>
                        <td className="px-4 py-3"><span className="rounded-md bg-blue-50 px-2 py-0.5 text-[11px] font-bold text-blue-700 dark:bg-blue-500/20 dark:text-blue-200">{a.action}</span></td>
                        <td className="px-4 py-3 font-medium">{a.entityType}</td>
                        <td className="max-w-xs truncate px-4 py-3 font-mono text-[11px]">{a.summary || a.entityId}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            )}
          </div>
        </div>
      )}

      {/* Confirmation dialog for audited Suspend / Reactivate */}
      {pendingStatusUser && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/70 p-4 backdrop-blur-sm">
          <div className="w-full max-w-md rounded-2xl border border-slate-200 bg-white p-6 shadow-2xl dark:border-slate-700 dark:bg-navy-surface">
            <h3 className="text-lg font-bold text-ink-primary dark:text-white">
              {pendingStatusUser.nextActive ? 'Reactivate Driver Account?' : 'Suspend Driver Account?'}
            </h3>
            <p className="mt-2 text-xs text-ink-secondary dark:text-slate-300">
              {pendingStatusUser.nextActive
                ? `${pendingStatusUser.name} will regain access immediately without losing any historical data.`
                : `${pendingStatusUser.name} will be blocked from protected app data immediately. All historical trips, payments, and records remain preserved.`}
            </p>
            <textarea
              rows={2}
              value={reason}
              onChange={(e) => setReason(e.target.value)}
              placeholder="Optional reason (recorded in immutable audit log)"
              className="mt-4 w-full rounded-xl border border-slate-200 px-3 py-2 text-xs dark:border-slate-600 dark:bg-navy-deep dark:text-white"
            />
            <div className="mt-5 flex justify-end gap-2">
              <button type="button" onClick={() => setPendingStatusUser(null)} className="rounded-xl border border-slate-200 px-4 py-2 text-xs font-semibold dark:border-slate-600 dark:text-slate-100">
                {t('cancel')}
              </button>
              <button
                type="button"
                disabled={updatingStatus}
                onClick={() => void confirmStatusChange()}
                className={`rounded-xl px-4 py-2 text-xs font-semibold text-white ${
                  pendingStatusUser.nextActive ? 'bg-emerald-600' : 'bg-rose-600'
                }`}
              >
                {updatingStatus ? 'Updating...' : pendingStatusUser.nextActive ? 'Confirm Reactivate' : 'Confirm Suspend'}
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};
