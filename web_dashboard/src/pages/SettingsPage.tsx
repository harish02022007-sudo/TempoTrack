import React from 'react';
import { Globe, Moon, Settings, ShieldCheck, Sun, Truck } from 'lucide-react';
import { useApp } from '../context/AppContext';

export const SettingsPage: React.FC = () => {
  const { language, setLanguage, theme, toggleTheme, t, userEmail } = useApp();

  return (
    <div className="space-y-6">
      <div>
        <h1 className="flex items-center gap-2 text-2xl font-bold tracking-tight text-ink-primary dark:text-white">
          <Settings className="h-6 w-6 text-brand-blue" />
          {t('nav_settings')}
        </h1>
        <p className="mt-1 text-sm text-ink-secondary dark:text-slate-400">
          Language, appearance & business profile preferences.
        </p>
      </div>

      <div className="grid grid-cols-1 gap-5 lg:grid-cols-2">
        {/* Appearance & Language */}
        <div className="rounded-2xl border border-slate-200/80 bg-white p-6 shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <h2 className="text-base font-bold text-ink-primary dark:text-white">Preferences</h2>

          <div className="mt-5 space-y-5">
            <div className="flex items-center justify-between">
              <div className="flex items-center gap-3">
                <Globe className="h-5 w-5 text-brand-cyan" />
                <div>
                  <p className="text-sm font-semibold text-ink-primary dark:text-white">{t('language')}</p>
                  <p className="text-xs text-ink-secondary dark:text-slate-400">English / தமிழ்</p>
                </div>
              </div>
              <div className="flex rounded-xl border border-slate-200 p-0.5 dark:border-navy-border">
                <button
                  type="button"
                  onClick={() => setLanguage('en')}
                  className={`rounded-lg px-3 py-1.5 text-xs font-semibold transition ${
                    language === 'en' ? 'bg-brand-blue text-white' : 'text-ink-secondary dark:text-slate-300'
                  }`}
                >
                  English
                </button>
                <button
                  type="button"
                  onClick={() => setLanguage('ta')}
                  className={`rounded-lg px-3 py-1.5 text-xs font-semibold transition ${
                    language === 'ta' ? 'bg-brand-blue text-white' : 'text-ink-secondary dark:text-slate-300'
                  }`}
                >
                  தமிழ்
                </button>
              </div>
            </div>

            <div className="flex items-center justify-between border-t border-slate-100 pt-5 dark:border-navy-border">
              <div className="flex items-center gap-3">
                {theme === 'light' ? (
                  <Sun className="h-5 w-5 text-amber-500" />
                ) : (
                  <Moon className="h-5 w-5 text-blue-400" />
                )}
                <div>
                  <p className="text-sm font-semibold text-ink-primary dark:text-white">Theme Mode</p>
                  <p className="text-xs text-ink-secondary dark:text-slate-400">
                    {theme === 'light' ? t('theme_light') : t('theme_dark')}
                  </p>
                </div>
              </div>
              <button
                type="button"
                onClick={toggleTheme}
                className="rounded-xl border border-slate-200 bg-slate-50 px-4 py-2 text-xs font-semibold text-ink-primary hover:border-brand-blue/50 dark:border-navy-border dark:bg-navy-deep dark:text-white"
              >
                Switch to {theme === 'light' ? t('theme_dark') : t('theme_light')}
              </button>
            </div>
          </div>
        </div>

        {/* Business Info */}
        <div className="rounded-2xl border border-slate-200/80 bg-white p-6 shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <h2 className="text-base font-bold text-ink-primary dark:text-white">Business & Sync Status</h2>
          <div className="mt-5 space-y-4 text-sm">
            <div className="flex items-center gap-3 rounded-xl bg-slate-50 p-3.5 dark:bg-navy-deep">
              <Truck className="h-5 w-5 text-brand-blue" />
              <div>
                <p className="font-semibold text-ink-primary dark:text-white">Mini-Tempo Operations</p>
                <p className="text-xs text-ink-secondary dark:text-slate-400">Tamil Nadu, India • Currency: INR (₹)</p>
              </div>
            </div>
            <div className="flex items-center gap-3 rounded-xl bg-cyan-50/80 p-3.5 dark:bg-cyan-500/10">
              <ShieldCheck className="h-5 w-5 text-cyan-600 dark:text-cyan-400" />
              <div>
                <p className="font-semibold text-cyan-900 dark:text-cyan-200">Signed in (Phase 1 Preview)</p>
                <p className="text-xs text-cyan-800/80 dark:text-cyan-300/80">
                  {userEmail} — Supabase Auth & RLS connect in Phase 2.
                </p>
              </div>
            </div>
          </div>
        </div>
      </div>
    </div>
  );
};
