import React from 'react';
import type { LucideIcon } from 'lucide-react';
import { ArrowDownRight, ArrowUpRight } from 'lucide-react';

interface KpiCardProps {
  title: string;
  value: string;
  subtitle?: string;
  trend?: string;
  trendPositive?: boolean;
  icon: LucideIcon;
  accent?: 'blue' | 'cyan' | 'teal' | 'emerald' | 'amber' | 'rose';
}

const accentStyles = {
  blue: {
    iconBg: 'bg-blue-600/10 text-blue-600 dark:bg-blue-500/20 dark:text-blue-300',
    glow: 'from-blue-500/10 via-transparent to-transparent',
  },
  cyan: {
    iconBg: 'bg-cyan-600/10 text-cyan-600 dark:bg-cyan-500/20 dark:text-cyan-300',
    glow: 'from-cyan-500/10 via-transparent to-transparent',
  },
  teal: {
    iconBg: 'bg-teal-600/10 text-teal-600 dark:bg-teal-500/20 dark:text-teal-300',
    glow: 'from-teal-500/10 via-transparent to-transparent',
  },
  emerald: {
    iconBg: 'bg-emerald-600/10 text-emerald-600 dark:bg-emerald-500/20 dark:text-emerald-300',
    glow: 'from-emerald-500/10 via-transparent to-transparent',
  },
  amber: {
    iconBg: 'bg-amber-600/10 text-amber-600 dark:bg-amber-500/20 dark:text-amber-300',
    glow: 'from-amber-500/10 via-transparent to-transparent',
  },
  rose: {
    iconBg: 'bg-rose-600/10 text-rose-600 dark:bg-rose-500/20 dark:text-rose-300',
    glow: 'from-rose-500/10 via-transparent to-transparent',
  },
};

export const KpiCard: React.FC<KpiCardProps> = ({
  title,
  value,
  subtitle,
  trend,
  trendPositive = true,
  icon: Icon,
  accent = 'blue',
}) => {
  const styles = accentStyles[accent];

  return (
    <div className="group relative overflow-hidden rounded-2xl border border-slate-200/80 bg-white p-5 shadow-soft transition-all duration-200 hover:-translate-y-0.5 hover:shadow-md dark:border-navy-border dark:bg-navy-surface">
      <div className={`pointer-events-none absolute inset-0 bg-gradient-to-br ${styles.glow} opacity-80`} />
      <div className="relative flex items-start justify-between gap-3">
        <div className="min-w-0">
          <p className="text-xs font-medium uppercase tracking-wider text-ink-secondary dark:text-slate-400">
            {title}
          </p>
          <p className="tabular-nums mt-2 text-2xl font-bold tracking-tight text-ink-primary dark:text-white">
            {value}
          </p>
        </div>
        <div className={`flex h-11 w-11 shrink-0 items-center justify-center rounded-xl ${styles.iconBg}`}>
          <Icon className="h-5 w-5" />
        </div>
      </div>

      {(subtitle || trend) && (
        <div className="relative mt-3 flex items-center justify-between gap-2 text-xs">
          {trend ? (
            <span
              className={`inline-flex items-center gap-0.5 font-semibold ${
                trendPositive ? 'text-emerald-600 dark:text-emerald-400' : 'text-rose-600 dark:text-rose-400'
              }`}
            >
              {trendPositive ? <ArrowUpRight className="h-3.5 w-3.5" /> : <ArrowDownRight className="h-3.5 w-3.5" />}
              {trend}
            </span>
          ) : (
            <span />
          )}
          {subtitle && (
            <span className="truncate text-ink-secondary dark:text-slate-400">{subtitle}</span>
          )}
        </div>
      )}
    </div>
  );
};
