import React from 'react';
import { Inbox } from 'lucide-react';

interface EmptyStateProps {
  title: string;
  description: string;
  actionLabel?: string;
  onAction?: () => void;
}

export const EmptyState: React.FC<EmptyStateProps> = ({
  title,
  description,
  actionLabel,
  onAction,
}) => (
  <div className="flex flex-col items-center justify-center rounded-2xl border border-dashed border-slate-300 bg-slate-50/70 px-6 py-12 text-center dark:border-navy-border dark:bg-navy-surface/50">
    <div className="flex h-12 w-12 items-center justify-center rounded-2xl bg-brand-blue/10 text-brand-blue dark:bg-brand-blue/20 dark:text-blue-300">
      <Inbox className="h-6 w-6" />
    </div>
    <h3 className="mt-4 text-sm font-semibold text-ink-primary dark:text-white">{title}</h3>
    <p className="mt-1 max-w-sm text-xs text-ink-secondary dark:text-slate-400">{description}</p>
    {actionLabel && onAction && (
      <button
        type="button"
        onClick={onAction}
        className="mt-4 rounded-xl bg-brand-blue px-4 py-2 text-xs font-semibold text-white shadow-glow transition hover:bg-blue-700"
      >
        {actionLabel}
      </button>
    )}
  </div>
);
