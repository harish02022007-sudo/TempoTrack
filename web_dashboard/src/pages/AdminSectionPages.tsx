import React, { useEffect, useState } from 'react';
import { Activity, Clock, Download, History, Megaphone, MessageSquare, RefreshCw, Truck, Users } from 'lucide-react';
import { useApp } from '../context/AppContext';
import { EmptyState } from '../components/ui/EmptyState';
import {
  adminSetDriverStatus,
  createAnnouncement,
  fetchActivityLogs,
  fetchAdminVehicles,
  fetchAnnouncements,
  fetchPlatformOverview,
  fetchSupportTickets,
  fetchSyncLogs,
  updateSupportTicketStatus,
  type ActivityLogRow,
  type AdminVehicleRow,
  type AnnouncementRow,
  type PlatformAuditRow,
  type PlatformSessionRow,
  type PlatformUserRow,
  type SupportTicketRow,
  type SyncLogRow,
} from '../services/mainAdminService';
import { downloadCSV } from '../utils/exports';

function extractMsg(err: unknown, fallback: string): string {
  if (err instanceof Error) return err.message;
  if (typeof err === 'object' && err !== null && 'message' in err) {
    return String((err as { message: unknown }).message);
  }
  return fallback;
}

export const DriversPage: React.FC = () => {
  const { t, notify } = useApp();
  const [drivers, setDrivers] = useState<PlatformUserRow[]>([]);
  const [vehicles, setVehicles] = useState<AdminVehicleRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = async () => {
    setLoading(true);
    setError(null);
    try {
      const [ov, veh] = await Promise.all([fetchPlatformOverview(), fetchAdminVehicles()]);
      setDrivers(ov.users.filter((u) => u.platformRole === 'driver'));
      setVehicles(veh);
    } catch (err) {
      setError(extractMsg(err, 'Failed to load drivers.'));
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const [selectedDriver, setSelectedDriver] = useState<PlatformUserRow | null>(null);
  const [confirmUser, setConfirmUser] = useState<{ id: string; name: string; nextActive: boolean } | null>(null);
  const [reason, setReason] = useState('');

  const handleConfirmToggle = async () => {
    if (!confirmUser) return;
    try {
      await adminSetDriverStatus(confirmUser.id, confirmUser.nextActive, reason);
      notify(confirmUser.nextActive ? `${confirmUser.name} reactivated.` : `${confirmUser.name} suspended.`, 'success');
      setConfirmUser(null);
      setReason('');
      await load();
    } catch (err) {
      notify(extractMsg(err, 'Failed to update status.'), 'warning');
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="flex items-center gap-2 text-2xl font-bold text-ink-primary dark:text-white">
            <Users className="h-6 w-6 text-brand-cyan" />
            {t('nav_drivers')}
          </h1>
          <p className="mt-1 text-sm text-ink-secondary dark:text-slate-300">{t('liveSupabase')}</p>
        </div>
        <button type="button" onClick={() => void load()} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
          <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
          {t('refresh')}
        </button>
      </div>

      {error && <div className="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-xs text-rose-700 dark:border-rose-500/40 dark:bg-rose-500/15 dark:text-rose-200">{error}</div>}

      {drivers.length === 0 ? (
        <EmptyState title={loading ? 'Loading drivers...' : t('emptyTitle')} description={t('emptyDesc')} />
      ) : (
        <div className="overflow-hidden rounded-2xl border border-slate-200/80 bg-white shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <div className="overflow-x-auto">
            <table className="w-full min-w-[740px] text-left text-sm">
              <thead className="bg-slate-50 text-[11px] font-semibold uppercase tracking-wider text-ink-secondary dark:bg-navy-deep/70 dark:text-slate-300">
                <tr>
                  <th className="px-5 py-3">{t('ma_col_user')}</th>
                  <th className="px-4 py-3">Assigned Vehicle (Read-only)</th>
                  <th className="px-4 py-3">{t('col_status')}</th>
                  <th className="px-4 py-3 text-right">{t('ma_col_action')}</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                {drivers.map((d) => {
                  const ownedVehicles = vehicles.filter((v) => v.ownerUserId === d.id);
                  return (
                    <tr key={d.id}>
                      <td className="px-5 py-3.5">
                        <p className="font-semibold text-ink-primary dark:text-white">{d.fullName}</p>
                        <p className="text-xs text-ink-secondary dark:text-slate-300">{d.phone || t('ma_noPhone')}</p>
                      </td>
                      <td className="px-4 py-3.5 text-xs text-ink-secondary dark:text-slate-200">
                        {ownedVehicles.length > 0
                          ? ownedVehicles.map((v) => `${v.registrationNo} (${v.vehicleName})`).join(', ')
                          : 'No linked vehicle yet'}
                      </td>
                      <td className="px-4 py-3.5">
                        <span className={`text-xs font-semibold ${d.isActive ? 'text-emerald-600 dark:text-emerald-400' : 'text-rose-600 dark:text-rose-400'}`}>
                          {d.isActive ? t('active') : t('inactive')}
                        </span>
                      </td>
                      <td className="px-4 py-3.5 text-right space-x-2 whitespace-nowrap">
                        <button type="button" onClick={() => setSelectedDriver(d)} className="rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-semibold text-brand-blue dark:border-slate-600 dark:text-brand-cyan">
                          Profile
                        </button>
                        <button type="button" onClick={() => { setReason(''); setConfirmUser({ id: d.id, name: d.fullName, nextActive: !d.isActive }); }} className="rounded-lg border border-slate-200 px-2.5 py-1 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:text-slate-100">
                          {d.isActive ? 'Suspend' : 'Reactivate'}
                        </button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        </div>
      )}

      {selectedDriver && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/70 p-4 backdrop-blur-sm">
          <div className="w-full max-w-md rounded-2xl border border-slate-200 bg-white p-6 shadow-2xl dark:border-slate-700 dark:bg-navy-surface">
            <h3 className="text-lg font-bold text-ink-primary dark:text-white">{selectedDriver.fullName}</h3>
            <p className="text-xs text-ink-secondary dark:text-slate-300">Read-only Driver Profile</p>
            <div className="mt-4 space-y-2 text-xs text-ink-primary dark:text-slate-200">
              <p><strong>User ID:</strong> <span className="font-mono">{selectedDriver.id}</span></p>
              <p><strong>Phone:</strong> {selectedDriver.phone || '—'}</p>
              <p><strong>Language:</strong> {selectedDriver.preferredLanguage.toUpperCase()}</p>
              <p><strong>Status:</strong> {selectedDriver.isActive ? 'Active' : 'Suspended'}</p>
              <p><strong>Registered:</strong> {new Date(selectedDriver.createdAt).toLocaleString('en-IN')}</p>
            </div>
            <div className="mt-5 flex justify-end">
              <button type="button" onClick={() => setSelectedDriver(null)} className="rounded-xl bg-brand-blue px-4 py-2 text-xs font-semibold text-white">Close</button>
            </div>
          </div>
        </div>
      )}

      {confirmUser && (
        <div className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/70 p-4 backdrop-blur-sm">
          <div className="w-full max-w-md rounded-2xl border border-slate-200 bg-white p-6 shadow-2xl dark:border-slate-700 dark:bg-navy-surface">
            <h3 className="text-lg font-bold text-ink-primary dark:text-white">
              {confirmUser.nextActive ? 'Reactivate Driver?' : 'Suspend Driver?'}
            </h3>
            <p className="mt-2 text-xs text-ink-secondary dark:text-slate-300">
              {confirmUser.nextActive
                ? 'Restores access without modifying historical records.'
                : 'Prevents access to protected data. Historical records remain preserved.'}
            </p>
            <textarea rows={2} value={reason} onChange={(e) => setReason(e.target.value)} placeholder="Optional reason (logged in audit history)" className="mt-3 w-full rounded-xl border border-slate-200 px-3 py-2 text-xs dark:border-slate-600 dark:bg-navy-deep dark:text-white" />
            <div className="mt-4 flex justify-end gap-2">
              <button type="button" onClick={() => setConfirmUser(null)} className="rounded-xl border border-slate-200 px-4 py-2 text-xs font-semibold dark:border-slate-600 dark:text-slate-100">{t('cancel')}</button>
              <button type="button" onClick={() => void handleConfirmToggle()} className={`rounded-xl px-4 py-2 text-xs font-semibold text-white ${confirmUser.nextActive ? 'bg-emerald-600' : 'bg-rose-600'}`}>
                Confirm
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
};

export const VehiclesPage: React.FC = () => {
  const { t } = useApp();
  const [vehicles, setVehicles] = useState<AdminVehicleRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = async () => {
    setLoading(true);
    setError(null);
    try {
      setVehicles(await fetchAdminVehicles());
    } catch (err) {
      setError(extractMsg(err, 'Failed to load vehicles.'));
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  return (
    <div className="space-y-6">
      <div className="flex flex-col gap-3 sm:flex-row sm:items-center sm:justify-between">
        <div>
          <h1 className="flex items-center gap-2 text-2xl font-bold text-ink-primary dark:text-white">
            <Truck className="h-6 w-6 text-brand-blue" />
            {t('nav_vehicles')}
          </h1>
          <p className="mt-1 text-sm text-ink-secondary dark:text-slate-300">{t('liveSupabase')}</p>
        </div>
        <button type="button" onClick={() => void load()} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
          <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
          {t('refresh')}
        </button>
      </div>

      {error && <div className="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-xs text-rose-700 dark:border-rose-500/40 dark:bg-rose-500/15 dark:text-rose-200">{error}</div>}

      {vehicles.length === 0 ? (
        <EmptyState title={loading ? 'Loading vehicles...' : t('emptyTitle')} description={t('emptyDesc')} />
      ) : (
        <div className="grid grid-cols-1 gap-4 md:grid-cols-2 xl:grid-cols-3">
          {vehicles.map((v) => (
            <div key={v.id} className="rounded-2xl border border-slate-200/80 bg-white p-5 shadow-soft dark:border-navy-border dark:bg-navy-surface">
              <p className="text-xs font-semibold uppercase tracking-wider text-brand-blue dark:text-brand-cyan">{v.registrationNo}</p>
              <h3 className="mt-1 text-base font-bold text-ink-primary dark:text-white">{v.vehicleName}</h3>
              <p className="mt-2 text-xs text-ink-secondary dark:text-slate-300">Type: {v.vehicleType} • Fuel: {v.fuelType} • Owner: {v.ownerName}</p>
              <p className={`mt-2 text-xs font-semibold ${v.isActive ? 'text-emerald-600 dark:text-emerald-400' : 'text-rose-600 dark:text-rose-400'}`}>
                {v.isActive ? t('active') : t('inactive')}
              </p>
            </div>
          ))}
        </div>
      )}
    </div>
  );
};

export const ActivityPage: React.FC = () => {
  const { t } = useApp();
  const [logs, setLogs] = useState<ActivityLogRow[]>([]);
  const [loading, setLoading] = useState(true);

  const load = async () => {
    setLoading(true);
    try {
      setLogs(await fetchActivityLogs());
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <h1 className="flex items-center gap-2 text-2xl font-bold text-ink-primary dark:text-white">
          <Activity className="h-6 w-6 text-brand-teal" />
          {t('nav_activity')}
        </h1>
        <button type="button" onClick={() => void load()} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
          <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
          {t('refresh')}
        </button>
      </div>
      {logs.length === 0 ? (
        <EmptyState title={loading ? 'Loading activity...' : t('emptyTitle')} description={t('emptyDesc')} />
      ) : (
        <div className="space-y-2">
          {logs.map((l) => (
            <div key={l.id} className="rounded-xl border border-slate-200 bg-white p-4 dark:border-navy-border dark:bg-navy-surface">
              <p className="text-sm font-semibold text-ink-primary dark:text-white">{l.eventType}</p>
              <p className="text-xs text-ink-secondary dark:text-slate-300">{l.description}</p>
              <p className="mt-1 text-[11px] text-ink-secondary dark:text-slate-400">{new Date(l.createdAt).toLocaleString('en-IN')}</p>
            </div>
          ))}
        </div>
      )}
    </div>
  );
};

export const SessionsPage: React.FC = () => {
  const { t } = useApp();
  const [sessions, setSessions] = useState<PlatformSessionRow[]>([]);
  const [loading, setLoading] = useState(true);

  const load = async () => {
    setLoading(true);
    try {
      const ov = await fetchPlatformOverview();
      setSessions(ov.sessions);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <h1 className="flex items-center gap-2 text-2xl font-bold text-ink-primary dark:text-white">
          <Clock className="h-6 w-6 text-brand-blue" />
          {t('nav_sessions')}
        </h1>
        <button type="button" onClick={() => void load()} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
          <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
          {t('refresh')}
        </button>
      </div>
      {sessions.length === 0 ? (
        <EmptyState title={loading ? 'Loading sessions...' : t('emptyTitle')} description={t('ma_kpi_sessionsSub')} />
      ) : (
        <div className="overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-soft dark:border-navy-border dark:bg-navy-surface">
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
                {sessions.map((s) => (
                  <tr key={s.id}>
                    <td className="px-5 py-3 font-semibold text-ink-primary dark:text-white">{s.userName}</td>
                    <td className="px-4 py-3 text-xs text-ink-secondary dark:text-slate-200">{s.userAgent}</td>
                    <td className="px-4 py-3 text-xs text-ink-secondary dark:text-slate-200">{new Date(s.loginAt).toLocaleString('en-IN')}</td>
                    <td className="px-4 py-3 text-xs font-semibold">{s.isActive ? t('active') : t('ma_signedOut')}</td>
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

export const AuditHistoryPage: React.FC = () => {
  const { t, notify } = useApp();
  const [logs, setLogs] = useState<PlatformAuditRow[]>([]);
  const [loading, setLoading] = useState(true);

  const load = async () => {
    setLoading(true);
    try {
      const ov = await fetchPlatformOverview();
      setLogs(ov.auditLogs);
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const exportCsv = () => {
    downloadCSV(
      `tempotrack-audit-${new Date().toISOString().slice(0, 10)}.csv`,
      ['Time', 'Action', 'Entity', 'Entity ID', 'Summary'],
      logs.map((a) => [a.createdAt, a.action, a.entityType, a.entityId, a.summary])
    );
    notify(`Exported ${logs.length} audit log(s).`, 'success');
  };

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <h1 className="flex items-center gap-2 text-2xl font-bold text-ink-primary dark:text-white">
          <History className="h-6 w-6 text-rose-500" />
          {t('nav_audit')}
        </h1>
        <div className="flex gap-2">
          <button type="button" onClick={() => void load()} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
            <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
            {t('refresh')}
          </button>
          <button type="button" onClick={exportCsv} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
            <Download className="h-3.5 w-3.5 text-brand-blue dark:text-brand-cyan" />
            {t('ma_exportAudit')}
          </button>
        </div>
      </div>
      {logs.length === 0 ? (
        <EmptyState title={loading ? 'Loading audit logs...' : t('emptyTitle')} description={t('ma_kpi_auditSub')} />
      ) : (
        <div className="overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-soft dark:border-navy-border dark:bg-navy-surface">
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
                {logs.map((a) => (
                  <tr key={a.id}>
                    <td className="whitespace-nowrap px-5 py-3 text-xs text-ink-secondary dark:text-slate-200">{new Date(a.createdAt).toLocaleString('en-IN')}</td>
                    <td className="px-4 py-3"><span className="rounded-md bg-blue-50 px-2 py-0.5 text-[11px] font-bold text-blue-700 dark:bg-blue-500/20 dark:text-blue-200">{a.action}</span></td>
                    <td className="px-4 py-3 font-medium text-ink-primary dark:text-white">{a.entityType}</td>
                    <td className="max-w-xs truncate px-4 py-3 font-mono text-[11px] text-ink-secondary dark:text-slate-300">{a.summary || a.entityId}</td>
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

export const SyncStatusPage: React.FC = () => {
  const { t, lastRefreshedAt } = useApp();
  const [logs, setLogs] = useState<SyncLogRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = async () => {
    setLoading(true);
    setError(null);
    try {
      setLogs(await fetchSyncLogs());
    } catch (err) {
      setError(extractMsg(err, 'Sync logs table unavailable — run migration 00009.'));
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const failed = logs.filter((l) => l.status === 'failed' || l.status === 'conflict').length;
  const succeeded = logs.filter((l) => l.status === 'success').length;

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <h1 className="flex items-center gap-2 text-2xl font-bold text-ink-primary dark:text-white">
          <RefreshCw className="h-6 w-6 text-brand-teal" />
          {t('nav_sync')}
        </h1>
        <button type="button" onClick={() => void load()} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
          <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
          {t('refresh')}
        </button>
      </div>

      <div className="grid grid-cols-1 gap-4 sm:grid-cols-3">
        <div className="rounded-2xl border border-slate-200 bg-white p-4 dark:border-navy-border dark:bg-navy-surface">
          <p className="text-xs text-ink-secondary dark:text-slate-300">Total Logged</p>
          <p className="mt-1 text-2xl font-bold text-ink-primary dark:text-white">{logs.length}</p>
        </div>
        <div className="rounded-2xl border border-slate-200 bg-white p-4 dark:border-navy-border dark:bg-navy-surface">
          <p className="text-xs text-ink-secondary dark:text-slate-300">Succeeded</p>
          <p className="mt-1 text-2xl font-bold text-emerald-600 dark:text-emerald-400">{succeeded}</p>
        </div>
        <div className="rounded-2xl border border-slate-200 bg-white p-4 dark:border-navy-border dark:bg-navy-surface">
          <p className="text-xs text-ink-secondary dark:text-slate-300">Failed / Conflicts</p>
          <p className="mt-1 text-2xl font-bold text-rose-600 dark:text-rose-400">{failed}</p>
        </div>
      </div>

      {error && <div className="rounded-xl border border-amber-200 bg-amber-50 px-4 py-3 text-xs text-amber-800 dark:border-amber-500/30 dark:bg-amber-500/15 dark:text-amber-200">{error}</div>}

      {logs.length === 0 ? (
        <EmptyState
          title="No sync logs recorded yet"
          description={`Flutter cloud sync integration pending — last web session check: ${lastRefreshedAt.toLocaleString('en-IN')}.`}
        />
      ) : (
        <div className="overflow-hidden rounded-2xl border border-slate-200 bg-white shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <div className="overflow-x-auto">
            <table className="w-full min-w-[680px] text-left text-sm">
              <thead className="bg-slate-50 text-[11px] font-semibold uppercase tracking-wider text-ink-secondary dark:bg-navy-deep/70 dark:text-slate-300">
                <tr>
                  <th className="px-5 py-3">Driver</th>
                  <th className="px-4 py-3">Entity</th>
                  <th className="px-4 py-3">Status</th>
                  <th className="px-4 py-3">Retries</th>
                  <th className="px-4 py-3">Error</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100 dark:divide-navy-border">
                {logs.map((l) => (
                  <tr key={l.id}>
                    <td className="px-5 py-3 font-semibold">{l.driverName}</td>
                    <td className="px-4 py-3 text-xs">{l.entityType} ({l.operation})</td>
                    <td className="px-4 py-3 text-xs font-semibold">{l.status}</td>
                    <td className="px-4 py-3 text-xs">{l.retryCount}</td>
                    <td className="px-4 py-3 text-xs text-rose-500">{l.errorMessage ?? '—'}</td>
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

export const SupportPage: React.FC = () => {
  const { t, notify } = useApp();
  const [tickets, setTickets] = useState<SupportTicketRow[]>([]);
  const [replyDrafts, setReplyDrafts] = useState<Record<string, string>>({});
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  const load = async () => {
    setLoading(true);
    setError(null);
    try {
      setTickets(await fetchSupportTickets());
    } catch (err) {
      setError(extractMsg(err, 'Failed to load support tickets.'));
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const updateStatus = async (id: string, status: SupportTicketRow['status'], reply?: string) => {
    try {
      await updateSupportTicketStatus(id, status, reply);
      notify(`Ticket updated (${status}).`, 'success');
      await load();
    } catch (err) {
      notify(extractMsg(err, 'Failed to update ticket.'), 'warning');
    }
  };

  return (
    <div className="space-y-6">
      <div className="flex items-center justify-between">
        <h1 className="flex items-center gap-2 text-2xl font-bold text-ink-primary dark:text-white">
          <MessageSquare className="h-6 w-6 text-brand-cyan" />
          {t('nav_support')}
        </h1>
        <button type="button" onClick={() => void load()} className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3.5 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-surface dark:text-slate-100">
          <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} />
          {t('refresh')}
        </button>
      </div>

      {error && <div className="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-xs text-rose-700 dark:border-rose-500/40 dark:bg-rose-500/15 dark:text-rose-200">{error}</div>}

      {tickets.length === 0 ? (
        <EmptyState title={loading ? 'Loading tickets...' : 'No support tickets yet'} description="Driver feedback and support requests appear here." />
      ) : (
        <div className="space-y-3">
          {tickets.map((tk) => (
            <div key={tk.id} className="rounded-2xl border border-slate-200 bg-white p-4 shadow-soft dark:border-navy-border dark:bg-navy-surface">
              <div className="flex flex-wrap items-center justify-between gap-2">
                <p className="font-bold text-ink-primary dark:text-white">{tk.subject}</p>
                <select
                  value={tk.status}
                  onChange={(e) => void updateStatus(tk.id, e.target.value as SupportTicketRow['status'])}
                  className="rounded-lg border border-slate-200 bg-slate-50 px-2.5 py-1 text-xs font-semibold dark:border-slate-600 dark:bg-navy-deep dark:text-slate-100"
                >
                  <option value="open">Open</option>
                  <option value="in_progress">In Progress</option>
                  <option value="resolved">Resolved</option>
                  <option value="closed">Closed</option>
                </select>
              </div>
              <p className="mt-1 text-sm text-ink-secondary dark:text-slate-200">{tk.message}</p>
              {tk.adminReply && (
                <p className="mt-2 rounded-lg bg-slate-50 px-3 py-2 text-xs text-ink-primary dark:bg-navy-deep dark:text-slate-200">
                  <strong>Admin reply:</strong> {tk.adminReply}
                </p>
              )}
              <div className="mt-3 flex gap-2">
                <input
                  type="text"
                  value={replyDrafts[tk.id] ?? ''}
                  onChange={(e) => setReplyDrafts((prev) => ({ ...prev, [tk.id]: e.target.value }))}
                  placeholder="Write admin reply..."
                  className="flex-1 rounded-lg border border-slate-200 px-3 py-1.5 text-xs dark:border-slate-600 dark:bg-navy-deep dark:text-white"
                />
                <button
                  type="button"
                  onClick={() => void updateStatus(tk.id, tk.status, replyDrafts[tk.id] ?? tk.adminReply ?? '')}
                  className="rounded-lg bg-brand-blue px-3 py-1.5 text-xs font-semibold text-white"
                >
                  Save Reply
                </button>
              </div>
              <p className="mt-2 text-[11px] text-ink-secondary dark:text-slate-400">{new Date(tk.createdAt).toLocaleString('en-IN')}</p>
            </div>
          ))}
        </div>
      )}
    </div>
  );
};

export const AnnouncementsPage: React.FC = () => {
  const { t, notify } = useApp();
  const [items, setItems] = useState<AnnouncementRow[]>([]);
  const [title, setTitle] = useState('');
  const [body, setBody] = useState('');
  const [audience, setAudience] = useState<'all' | 'drivers'>('drivers');
  const [loading, setLoading] = useState(true);
  const [saving, setSaving] = useState(false);

  const load = async () => {
    setLoading(true);
    try {
      setItems(await fetchAnnouncements());
    } finally {
      setLoading(false);
    }
  };

  useEffect(() => {
    void load();
  }, []);

  const handlePublish = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!title.trim() || !body.trim()) return;
    setSaving(true);
    try {
      await createAnnouncement(title, body, audience);
      setTitle('');
      setBody('');
      notify('Announcement published!', 'success');
      await load();
    } catch (err) {
      notify(extractMsg(err, 'Failed to publish announcement.'), 'warning');
    } finally {
      setSaving(false);
    }
  };

  return (
    <div className="space-y-6">
      <h1 className="flex items-center gap-2 text-2xl font-bold text-ink-primary dark:text-white">
        <Megaphone className="h-6 w-6 text-brand-blue dark:text-brand-cyan" />
        {t('nav_announcements')}
      </h1>

      <form onSubmit={handlePublish} className="space-y-3 rounded-2xl border border-slate-200 bg-white p-5 shadow-soft dark:border-navy-border dark:bg-navy-surface">
        <input type="text" required value={title} onChange={(e) => setTitle(e.target.value)} placeholder="Announcement title" className="w-full rounded-xl border border-slate-200 bg-slate-50 px-3.5 py-2.5 text-sm dark:border-slate-600 dark:bg-navy-deep dark:text-white" />
        <textarea required rows={3} value={body} onChange={(e) => setBody(e.target.value)} placeholder="Message for drivers..." className="w-full rounded-xl border border-slate-200 bg-slate-50 px-3.5 py-2.5 text-sm dark:border-slate-600 dark:bg-navy-deep dark:text-white" />
        <div className="flex flex-wrap items-center justify-between gap-2">
          <select value={audience} onChange={(e) => setAudience(e.target.value as 'all' | 'drivers')} className="rounded-xl border border-slate-200 bg-slate-50 px-3 py-2 text-xs font-semibold dark:border-slate-600 dark:bg-navy-deep dark:text-white">
            <option value="drivers">Drivers</option>
            <option value="all">All Users</option>
          </select>
          <button type="submit" disabled={saving} className="rounded-xl bg-brand-blue px-4 py-2 text-xs font-semibold text-white">
            {saving ? 'Publishing...' : 'Publish Announcement'}
          </button>
        </div>
      </form>

      {items.length === 0 ? (
        <EmptyState title={loading ? 'Loading...' : 'No announcements yet'} description="Published platform announcements appear here." />
      ) : (
        <div className="space-y-3">
          {items.map((a) => (
            <div key={a.id} className="rounded-2xl border border-slate-200 bg-white p-4 shadow-soft dark:border-navy-border dark:bg-navy-surface">
              <div className="flex items-center justify-between gap-2">
                <p className="font-bold text-ink-primary dark:text-white">{a.title}</p>
                <span className="rounded-full bg-blue-50 px-2.5 py-0.5 text-[11px] font-semibold text-blue-700 dark:bg-blue-500/20 dark:text-blue-200">{a.audience}</span>
              </div>
              <p className="mt-1 text-sm text-ink-secondary dark:text-slate-200">{a.body}</p>
              <p className="mt-2 text-[11px] text-ink-secondary dark:text-slate-400">{new Date(a.createdAt).toLocaleString('en-IN')}</p>
            </div>
          ))}
        </div>
      )}
    </div>
  );
};
