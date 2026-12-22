import React from 'react';
import type { TripStatus } from '../../types';
import { useApp } from '../../context/AppContext';

export const StatusBadge: React.FC<{ status: TripStatus }> = ({ status }) => {
  const { t } = useApp();
  const styles: Record<TripStatus, string> = {
    Completed: 'bg-emerald-50 text-emerald-700 ring-emerald-200 dark:bg-emerald-500/15 dark:text-emerald-300 dark:ring-emerald-500/30',
    'In Progress': 'bg-blue-50 text-blue-700 ring-blue-200 dark:bg-blue-500/15 dark:text-blue-300 dark:ring-blue-500/30',
    Planned: 'bg-amber-50 text-amber-700 ring-amber-200 dark:bg-amber-500/15 dark:text-amber-300 dark:ring-amber-500/30',
    Cancelled: 'bg-rose-50 text-rose-700 ring-rose-200 dark:bg-rose-500/15 dark:text-rose-300 dark:ring-rose-500/30',
  };

  const labelKey = status === 'In Progress' ? 'status_InProgress' : `status_${status}`;

  return (
    <span className={`inline-flex items-center gap-1.5 whitespace-nowrap rounded-full px-2.5 py-0.5 text-xs font-semibold ring-1 ring-inset ${styles[status]}`}>
      <span className="h-1.5 w-1.5 rounded-full bg-current" />
      {t(labelKey)}
    </span>
  );
};

export const SyncBadge: React.FC<{ status: 'synced' | 'pending' }> = ({ status }) => {
  const { language } = useApp();
  const isSynced = status === 'synced';
  const label = isSynced
    ? language === 'ta' ? 'ஒத்திசைந்தது' : 'Synced'
    : language === 'ta' ? 'நிலுவையில்' : 'Pending';

  return (
    <span
      className={`inline-flex items-center gap-1 whitespace-nowrap rounded-md px-2 py-0.5 text-[11px] font-medium ${
        isSynced
          ? 'bg-teal-50 text-teal-700 dark:bg-teal-500/15 dark:text-teal-300'
          : 'bg-amber-50 text-amber-700 dark:bg-amber-500/15 dark:text-amber-300'
      }`}
    >
      <span className={`h-1.5 w-1.5 rounded-full ${isSynced ? 'bg-teal-500' : 'bg-amber-500 animate-pulse'}`} />
      {label}
    </span>
  );
};
