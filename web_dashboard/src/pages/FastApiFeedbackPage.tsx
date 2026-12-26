import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  CheckCircle2,
  Download,
  MessageSquare,
  RefreshCw,
  RotateCcw,
  Star,
} from 'lucide-react';
import { apiRequest } from '../lib/apiClient';
import { useApp } from '../context/AppContext';
import { EmptyState } from '../components/ui/EmptyState';
import { downloadCSV } from '../utils/exports';

interface DriverFeedbackRow {
  id: string;
  driver_id: string;
  feedback_type: 'review' | 'feedback' | 'suggestion' | 'bug' | string;
  rating: number | null;
  subject: string | null;
  message: string;
  status: 'open' | 'reviewed' | 'resolved' | string;
  admin_reply: string | null;
  created_at: string;
  updated_at: string;
  driver_name: string;
  driver_email: string;
  driver_phone: string | null;
}

const filterCls =
  'rounded-xl border border-slate-200 bg-white px-2.5 py-1.5 text-xs font-medium text-ink-primary focus:border-brand-blue focus:outline-none dark:border-slate-600 dark:bg-navy-surface dark:text-white';

const fmtDateTime = (iso: string) =>
  iso ? new Date(iso).toLocaleString('en-IN', { dateStyle: 'medium', timeStyle: 'short' }) : '—';

const statusBadgeCls = (status: string) => {
  if (status === 'resolved') {
    return 'bg-emerald-50 text-emerald-700 dark:bg-emerald-500/15 dark:text-emerald-300';
  }
  if (status === 'reviewed') {
    return 'bg-sky-50 text-sky-700 dark:bg-sky-500/15 dark:text-sky-300';
  }
  return 'bg-amber-50 text-amber-700 dark:bg-amber-500/15 dark:text-amber-300';
};

export const FastApiFeedbackPage: React.FC = () => {
  const { searchQuery } = useApp();
  const [items, setItems] = useState<DriverFeedbackRow[]>([]);
  const [loading, setLoading] = useState(true);
  const [error, setError] = useState<string | null>(null);

  // Filters
  const [driverFilter, setDriverFilter] = useState('');
  const [typeFilter, setTypeFilter] = useState('');
  const [ratingFilter, setRatingFilter] = useState('');
  const [statusFilter, setStatusFilter] = useState('');
  const [dateFrom, setDateFrom] = useState('');
  const [dateTo, setDateTo] = useState('');

  // Inline reply state
  const [draftReplies, setDraftReplies] = useState<Record<string, string>>({});
  const [draftStatuses, setDraftStatuses] = useState<Record<string, string>>({});
  const [savingId, setSavingId] = useState<string | null>(null);
  const [saveNotice, setSaveNotice] = useState<string | null>(null);

  const loadFeedback = useCallback(async () => {
    setLoading(true);
    setError(null);
    try {
      const res = await apiRequest<DriverFeedbackRow[]>('/api/v1/admin/feedback');
      const rows = Array.isArray(res) ? res : [];
      setItems(rows);
      const replyMap: Record<string, string> = {};
      const statusMap: Record<string, string> = {};
      for (const r of rows) {
        replyMap[r.id] = r.admin_reply ?? '';
        statusMap[r.id] = r.status;
      }
      setDraftReplies(replyMap);
      setDraftStatuses(statusMap);
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Failed to load driver feedback.');
    } finally {
      setLoading(false);
    }
  }, []);

  useEffect(() => {
    void loadFeedback();
  }, [loadFeedback]);

  const driverNames = useMemo(
    () => Array.from(new Set(items.map((i) => i.driver_name).filter(Boolean))).sort(),
    [items],
  );

  const filtered = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    return items.filter((item) => {
      if (driverFilter && item.driver_name !== driverFilter) return false;
      if (typeFilter && item.feedback_type !== typeFilter) return false;
      if (ratingFilter) {
        if (ratingFilter === 'unrated') {
          if (item.rating !== null) return false;
        } else if (String(item.rating ?? '') !== ratingFilter) {
          return false;
        }
      }
      if (statusFilter && item.status !== statusFilter) return false;
      const isoDate = item.created_at ? item.created_at.slice(0, 10) : '';
      if (dateFrom && isoDate < dateFrom) return false;
      if (dateTo && isoDate > dateTo) return false;
      if (q) {
        const hay = `${item.driver_name} ${item.driver_email} ${item.subject ?? ''} ${item.message} ${item.admin_reply ?? ''} ${item.feedback_type}`.toLowerCase();
        if (!hay.includes(q)) return false;
      }
      return true;
    });
  }, [items, driverFilter, typeFilter, ratingFilter, statusFilter, dateFrom, dateTo, searchQuery]);

  const kpis = useMemo(() => {
    const total = items.length;
    const rated = items.filter((i) => i.rating !== null && i.rating !== undefined);
    const avg = rated.length > 0 ? rated.reduce((s, r) => s + Number(r.rating), 0) / rated.length : 0;
    const openCount = items.filter((i) => i.status === 'open').length;
    const resolvedCount = items.filter((i) => i.status === 'resolved').length;
    return { total, avg, ratedCount: rated.length, openCount, resolvedCount };
  }, [items]);

  const clearFilters = () => {
    setDriverFilter('');
    setTypeFilter('');
    setRatingFilter('');
    setStatusFilter('');
    setDateFrom('');
    setDateTo('');
  };

  const handleSave = async (row: DriverFeedbackRow) => {
    setSavingId(row.id);
    setSaveNotice(null);
    try {
      const nextStatus = draftStatuses[row.id] ?? row.status;
      const nextReply = (draftReplies[row.id] ?? '').trim();
      const updated = await apiRequest<{
        id: string;
        status: string;
        admin_reply: string | null;
        updated_at: string;
      }>(`/api/v1/admin/feedback/${row.id}`, {
        method: 'PATCH',
        body: JSON.stringify({
          status: nextStatus,
          admin_reply: nextReply || null,
        }),
      });
      setItems((prev) =>
        prev.map((item) =>
          item.id === row.id
            ? {
                ...item,
                status: updated.status,
                admin_reply: updated.admin_reply,
                updated_at: updated.updated_at,
              }
            : item,
        ),
      );
      setSaveNotice(`Updated response for ${row.driver_name}.`);
    } catch (e) {
      setError(e instanceof Error ? e.message : 'Failed to update feedback.');
    } finally {
      setSavingId(null);
    }
  };

  const handleExport = () => {
    downloadCSV(
      'driver-reviews-feedback.csv',
      ['Submitted At', 'Driver', 'Email', 'Phone', 'Type', 'Rating', 'Status', 'Subject', 'Message', 'Admin Reply'],
      filtered.map((r) => [
        fmtDateTime(r.created_at),
        r.driver_name,
        r.driver_email,
        r.driver_phone ?? '',
        r.feedback_type,
        r.rating ?? 'N/A',
        r.status,
        r.subject ?? '',
        r.message,
        r.admin_reply ?? '',
      ]),
    );
  };

  return (
    <div className="space-y-6">
      {/* Header */}
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h1 className="text-2xl font-bold text-ink-primary dark:text-white">
            Driver Reviews & Feedback
          </h1>
          <p className="text-sm text-ink-secondary dark:text-slate-400">
            Real-time reviews, star ratings, feedback, suggestions, and bug reports sent by drivers.
          </p>
        </div>
        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={handleExport}
            disabled={filtered.length === 0}
            className="inline-flex items-center gap-1.5 rounded-xl border border-slate-200 bg-white px-3 py-2 text-xs font-semibold text-ink-primary hover:bg-slate-50 disabled:opacity-50 dark:border-slate-700 dark:bg-navy-surface dark:text-white"
          >
            <Download className="h-3.5 w-3.5" /> Export CSV
          </button>
          <button
            type="button"
            onClick={() => void loadFeedback()}
            className="inline-flex items-center gap-1.5 rounded-xl bg-brand-blue px-3 py-2 text-xs font-semibold text-white hover:opacity-95"
          >
            <RefreshCw className={`h-3.5 w-3.5 ${loading ? 'animate-spin' : ''}`} /> Refresh
          </button>
        </div>
      </div>

      {/* KPI Cards */}
      <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
        <div className="rounded-2xl border border-slate-200 bg-white p-4 shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <div className="flex items-center justify-between text-xs font-semibold text-ink-secondary dark:text-slate-400">
            <span>Total Submissions</span>
            <MessageSquare className="h-4 w-4 text-brand-blue" />
          </div>
          <p className="mt-2 text-2xl font-bold text-ink-primary dark:text-white">{kpis.total}</p>
        </div>
        <div className="rounded-2xl border border-slate-200 bg-white p-4 shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <div className="flex items-center justify-between text-xs font-semibold text-ink-secondary dark:text-slate-400">
            <span>Average Rating</span>
            <Star className="h-4 w-4 fill-amber-400 text-amber-400" />
          </div>
          <p className="mt-2 text-2xl font-bold text-ink-primary dark:text-white">
            {kpis.ratedCount > 0 ? `${kpis.avg.toFixed(1)} / 5` : '—'}
          </p>
          <p className="text-[11px] text-ink-secondary dark:text-slate-400">
            {kpis.ratedCount} rated item(s)
          </p>
        </div>
        <div className="rounded-2xl border border-slate-200 bg-white p-4 shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <div className="flex items-center justify-between text-xs font-semibold text-ink-secondary dark:text-slate-400">
            <span>Open Items</span>
            <span className="h-2.5 w-2.5 rounded-full bg-amber-400" />
          </div>
          <p className="mt-2 text-2xl font-bold text-amber-600 dark:text-amber-300">
            {kpis.openCount}
          </p>
        </div>
        <div className="rounded-2xl border border-slate-200 bg-white p-4 shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <div className="flex items-center justify-between text-xs font-semibold text-ink-secondary dark:text-slate-400">
            <span>Resolved</span>
            <CheckCircle2 className="h-4 w-4 text-emerald-500" />
          </div>
          <p className="mt-2 text-2xl font-bold text-emerald-600 dark:text-emerald-300">
            {kpis.resolvedCount}
          </p>
        </div>
      </div>

      {/* Filters */}
      <div className="flex flex-wrap items-center gap-2 rounded-2xl border border-slate-200 bg-white p-3 shadow-soft dark:border-navy-border dark:bg-navy-surface">
        <select
          value={driverFilter}
          onChange={(e) => setDriverFilter(e.target.value)}
          className={filterCls}
        >
          <option value="">All Drivers</option>
          {driverNames.map((n) => (
            <option key={n} value={n}>
              {n}
            </option>
          ))}
        </select>

        <select
          value={typeFilter}
          onChange={(e) => setTypeFilter(e.target.value)}
          className={filterCls}
        >
          <option value="">All Types</option>
          <option value="review">Review</option>
          <option value="feedback">Feedback</option>
          <option value="suggestion">Suggestion</option>
          <option value="bug">Bug Report</option>
        </select>

        <select
          value={ratingFilter}
          onChange={(e) => setRatingFilter(e.target.value)}
          className={filterCls}
        >
          <option value="">All Ratings</option>
          <option value="5">5 Stars</option>
          <option value="4">4 Stars</option>
          <option value="3">3 Stars</option>
          <option value="2">2 Stars</option>
          <option value="1">1 Star</option>
          <option value="unrated">Unrated</option>
        </select>

        <select
          value={statusFilter}
          onChange={(e) => setStatusFilter(e.target.value)}
          className={filterCls}
        >
          <option value="">All Statuses</option>
          <option value="open">Open</option>
          <option value="reviewed">Reviewed</option>
          <option value="resolved">Resolved</option>
        </select>

        <input
          type="date"
          value={dateFrom}
          onChange={(e) => setDateFrom(e.target.value)}
          className={filterCls}
          aria-label="From date"
        />
        <input
          type="date"
          value={dateTo}
          onChange={(e) => setDateTo(e.target.value)}
          className={filterCls}
          aria-label="To date"
        />

        <button
          type="button"
          onClick={clearFilters}
          className="inline-flex items-center gap-1 rounded-xl border border-slate-200 px-2.5 py-1.5 text-xs font-semibold text-ink-secondary hover:bg-slate-50 dark:border-slate-600 dark:text-slate-300"
        >
          <RotateCcw className="h-3.5 w-3.5" /> Clear
        </button>

        <span className="ml-auto text-xs font-semibold text-ink-secondary dark:text-slate-400">
          {filtered.length} of {items.length} shown
        </span>
      </div>

      {error && (
        <div className="rounded-xl border border-rose-200 bg-rose-50 px-4 py-3 text-xs font-semibold text-rose-700 dark:border-rose-500/30 dark:bg-rose-500/10 dark:text-rose-300">
          {error}
        </div>
      )}
      {saveNotice && (
        <div className="rounded-xl border border-emerald-200 bg-emerald-50 px-4 py-3 text-xs font-semibold text-emerald-700 dark:border-emerald-500/30 dark:bg-emerald-500/10 dark:text-emerald-300">
          {saveNotice}
        </div>
      )}

      {/* List */}
      {loading ? (
        <div className="rounded-2xl border border-slate-200 bg-white p-10 text-center text-sm font-semibold text-ink-secondary dark:border-navy-border dark:bg-navy-surface dark:text-slate-300">
          Loading driver reviews & feedback...
        </div>
      ) : filtered.length === 0 ? (
        <EmptyState
          title="No matching records found"
          description="Try adjusting your search query or filters."
        />
      ) : (
        <div className="space-y-4">
          {filtered.map((row) => (
            <div
              key={row.id}
              className="rounded-2xl border border-slate-200 bg-white p-5 shadow-soft dark:border-navy-border dark:bg-navy-surface"
            >
              <div className="flex flex-wrap items-start justify-between gap-3">
                <div>
                  <div className="flex flex-wrap items-center gap-2">
                    <span className="text-sm font-bold text-ink-primary dark:text-white">
                      {row.driver_name}
                    </span>
                    <span className="text-xs text-ink-secondary dark:text-slate-400">
                      {row.driver_email || row.driver_phone || '—'}
                    </span>
                    <span className="rounded-lg bg-brand-blue/10 px-2 py-0.5 text-[10px] font-bold uppercase text-brand-blue">
                      {row.feedback_type}
                    </span>
                    <span
                      className={`rounded-lg px-2 py-0.5 text-[10px] font-bold uppercase ${statusBadgeCls(row.status)}`}
                    >
                      {row.status}
                    </span>
                  </div>
                  <p className="mt-1 text-xs text-ink-secondary dark:text-slate-400">
                    Submitted on {fmtDateTime(row.created_at)}
                  </p>
                </div>

                {row.rating !== null && (
                  <div className="inline-flex items-center gap-1 rounded-xl bg-amber-50 px-2.5 py-1 dark:bg-amber-500/15">
                    {Array.from({ length: 5 }).map((_, i) => (
                      <Star
                        key={i}
                        className={`h-3.5 w-3.5 ${
                          i < Number(row.rating)
                            ? 'fill-amber-400 text-amber-400'
                            : 'text-slate-300 dark:text-slate-600'
                        }`}
                      />
                    ))}
                    <span className="ml-1 text-xs font-bold text-amber-700 dark:text-amber-300">
                      {row.rating}/5
                    </span>
                  </div>
                )}
              </div>

              {row.subject && (
                <h3 className="mt-3 text-sm font-semibold text-ink-primary dark:text-white">
                  {row.subject}
                </h3>
              )}
              <p className="mt-1 whitespace-pre-wrap text-sm text-ink-secondary dark:text-slate-300">
                {row.message}
              </p>

              {/* Admin Reply & Status Controls */}
              <div className="mt-4 flex flex-col gap-2 border-t border-slate-100 pt-3 sm:flex-row sm:items-center dark:border-slate-700/60">
                <input
                  type="text"
                  value={draftReplies[row.id] ?? ''}
                  onChange={(e) =>
                    setDraftReplies((prev) => ({ ...prev, [row.id]: e.target.value }))
                  }
                  placeholder="Write an Admin reply visible to the driver..."
                  className="flex-1 rounded-xl border border-slate-200 bg-slate-50 px-3 py-2 text-xs text-ink-primary focus:border-brand-blue focus:outline-none dark:border-slate-600 dark:bg-navy-deep dark:text-white"
                />
                <select
                  value={draftStatuses[row.id] ?? row.status}
                  onChange={(e) =>
                    setDraftStatuses((prev) => ({ ...prev, [row.id]: e.target.value }))
                  }
                  className={filterCls}
                >
                  <option value="open">Open</option>
                  <option value="reviewed">Reviewed</option>
                  <option value="resolved">Resolved</option>
                </select>
                <button
                  type="button"
                  disabled={savingId === row.id}
                  onClick={() => void handleSave(row)}
                  className="rounded-xl bg-brand-blue px-4 py-2 text-xs font-semibold text-white hover:opacity-95 disabled:opacity-50"
                >
                  {savingId === row.id ? 'Saving...' : 'Save Reply'}
                </button>
              </div>
            </div>
          ))}
        </div>
      )}
    </div>
  );
};
