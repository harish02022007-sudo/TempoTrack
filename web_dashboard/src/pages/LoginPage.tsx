import React, { useState } from 'react';
import { ArrowRight, Globe, Lock, Mail, ShieldCheck, Truck } from 'lucide-react';
import { useApp } from '../context/AppContext';

export const LoginPage: React.FC = () => {
  const { loginWithSupabase, supabaseReady, language, setLanguage, t } = useApp();
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState<string | null>(null);

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault();
    setError(null);
    setSubmitting(true);
    try {
      await loginWithSupabase(email.trim(), password);
    } catch (err) {
      setError(err instanceof Error ? err.message : 'Sign in failed.');
    } finally {
      setSubmitting(false);
    }
  };

  return (
    <div className="flex min-h-screen flex-col bg-surface-light dark:bg-navy-deep lg:flex-row">
      {/* Left branding hero */}
      <div className="relative flex flex-col justify-between overflow-hidden bg-navy-deep px-8 py-10 text-white lg:w-[46%] lg:px-14 lg:py-14">
        <div className="pointer-events-none absolute -left-24 -top-24 h-72 w-72 rounded-full bg-brand-blue/25 blur-3xl" />
        <div className="pointer-events-none absolute -bottom-24 right-0 h-80 w-80 rounded-full bg-brand-cyan/20 blur-3xl" />

        <div className="relative flex items-center justify-between">
          <div className="flex items-center gap-3">
            <div className="flex h-11 w-11 items-center justify-center rounded-2xl bg-gradient-to-br from-brand-blue via-brand-electric to-brand-cyan shadow-glow">
              <Truck className="h-6 w-6 text-white" />
            </div>
            <div>
              <p className="text-lg font-bold tracking-tight">{t('appName')}</p>
              <p className="text-xs text-cyan-300">Main Admin Web Portal</p>
            </div>
          </div>
          <button
            type="button"
            onClick={() => setLanguage(language === 'en' ? 'ta' : 'en')}
            className="inline-flex items-center gap-1.5 rounded-xl border border-white/15 bg-white/5 px-3 py-1.5 text-xs font-semibold text-white transition hover:bg-white/10"
          >
            <Globe className="h-3.5 w-3.5" />
            {language === 'en' ? 'தமிழ்' : 'English'}
          </button>
        </div>

        <div className="relative my-12 space-y-5">
          <span className="inline-flex items-center gap-1.5 rounded-full bg-emerald-500/15 px-3 py-1 text-xs font-semibold text-emerald-300 ring-1 ring-emerald-500/30">
            <ShieldCheck className="h-3.5 w-3.5" />
            {supabaseReady ? 'Main Admin Only Portal' : 'Supabase Config Pending'}
          </span>
          <h1 className="text-3xl font-extrabold leading-tight tracking-tight sm:text-4xl">
            {t('tagline')}
          </h1>
          <p className="max-w-md text-sm leading-relaxed text-slate-300">
            Platform monitoring dashboard reserved exclusively for the TempoTrack Main Admin.
            Drivers sign in using the TempoTrack Android app.
          </p>
        </div>

        <div className="relative grid grid-cols-3 gap-4 border-t border-white/10 pt-6 text-xs">
          <div>
            <p className="text-lg font-bold text-white">Web</p>
            <p className="text-slate-400">Main Admin Only</p>
          </div>
          <div>
            <p className="text-lg font-bold text-cyan-300">Android</p>
            <p className="text-slate-400">Drivers Only</p>
          </div>
          <div>
            <p className="text-lg font-bold text-teal-300">RLS</p>
            <p className="text-slate-400">Read-Only Guard</p>
          </div>
        </div>
      </div>

      {/* Right login card */}
      <div className="flex flex-1 items-center justify-center p-6 sm:p-12">
        <div className="w-full max-w-md rounded-3xl border border-slate-200 bg-white p-8 shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <h2 className="text-2xl font-bold text-ink-primary dark:text-white">
            Main Admin Sign In
          </h2>
          <p className="mt-1.5 text-sm text-ink-secondary dark:text-slate-300">
            Sign in with your authorized platform-owner account.
          </p>

          {error && (
            <div className="mt-4 rounded-xl border border-rose-200 bg-rose-50 px-3.5 py-2.5 text-xs font-medium text-rose-700 dark:border-rose-500/40 dark:bg-rose-500/15 dark:text-rose-200">
              {error}
            </div>
          )}

          <form onSubmit={handleSubmit} className="mt-6 space-y-4">
            <div>
              <label className="mb-1.5 block text-xs font-semibold uppercase tracking-wide text-ink-secondary dark:text-slate-300">
                {t('emailLabel')}
              </label>
              <div className="relative">
                <Mail className="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" />
                <input
                  type="email"
                  required
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  placeholder="admin@example.com"
                  className="w-full rounded-xl border border-slate-200 bg-slate-50 py-3 pl-10 pr-4 text-sm text-ink-primary focus:border-brand-blue focus:bg-white focus:outline-none focus:ring-2 focus:ring-brand-blue/20 dark:border-slate-600 dark:bg-navy-deep dark:text-white"
                />
              </div>
            </div>

            <div>
              <label className="mb-1.5 block text-xs font-semibold uppercase tracking-wide text-ink-secondary dark:text-slate-300">
                {t('passwordLabel')}
              </label>
              <div className="relative">
                <Lock className="pointer-events-none absolute left-3.5 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" />
                <input
                  type="password"
                  required
                  value={password}
                  onChange={(e) => setPassword(e.target.value)}
                  placeholder="Enter password"
                  className="w-full rounded-xl border border-slate-200 bg-slate-50 py-3 pl-10 pr-4 text-sm text-ink-primary focus:border-brand-blue focus:bg-white focus:outline-none focus:ring-2 focus:ring-brand-blue/20 dark:border-slate-600 dark:bg-navy-deep dark:text-white"
                />
              </div>
            </div>

            <button
              type="submit"
              disabled={submitting || !supabaseReady}
              className="flex w-full items-center justify-center gap-2 rounded-xl bg-gradient-to-r from-brand-blue to-brand-electric px-4 py-3 text-sm font-semibold text-white shadow-glow transition hover:opacity-95 disabled:opacity-50"
            >
              <span>{submitting ? 'Signing in...' : t('signIn')}</span>
              <ArrowRight className="h-4 w-4" />
            </button>
          </form>

          <p className="mt-5 rounded-xl border border-cyan-200/80 bg-cyan-50/70 p-3 text-xs text-cyan-900 dark:border-cyan-500/30 dark:bg-cyan-500/10 dark:text-cyan-200">
            <strong>Drivers:</strong> Please use the <strong>TempoTrack Android app</strong> to record trips, payments, diesel purchases & expenses.
          </p>
        </div>
      </div>
    </div>
  );
};
