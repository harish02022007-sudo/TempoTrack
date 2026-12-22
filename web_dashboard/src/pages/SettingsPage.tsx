import React, { useEffect, useState } from 'react';
import { Globe, Moon, Save, Settings, ShieldCheck, Sun } from 'lucide-react';
import { useApp } from '../context/AppContext';
import { fetchPlatformSettings, updatePlatformSetting } from '../services/mainAdminService';

export const SettingsPage: React.FC = () => {
  const { language, setLanguage, theme, toggleTheme, t, userEmail, notify } = useApp();
  const [platformName, setPlatformName] = useState('TempoTrack');
  const [appVersion, setAppVersion] = useState('1.0.0');
  const [maintenanceMode, setMaintenanceMode] = useState(false);
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    fetchPlatformSettings()
      .then((map) => {
        if (map.platform_name) setPlatformName(map.platform_name.replace(/^"|"$/g, ''));
        if (map.app_version) setAppVersion(map.app_version.replace(/^"|"$/g, ''));
        if (map.maintenance_mode) setMaintenanceMode(map.maintenance_mode === 'true');
      })
      .catch(() => {});
  }, []);

  const handleSavePlatform = async (e: React.FormEvent) => {
    e.preventDefault();
    setSaving(true);
    try {
      await Promise.all([
        updatePlatformSetting('platform_name', platformName.trim() || 'TempoTrack'),
        updatePlatformSetting('app_version', appVersion.trim() || '1.0.0'),
        updatePlatformSetting('maintenance_mode', maintenanceMode),
      ]);
      notify('Platform settings saved to Supabase!', 'success');
    } catch (err) {
      notify(err instanceof Error ? err.message : 'Failed to save platform settings.', 'warning');
    } finally {
      setSaving(false);
    }
  };

  return (
    <div className="space-y-6">
      <div>
        <h1 className="flex items-center gap-2 text-2xl font-bold tracking-tight text-ink-primary dark:text-white">
          <Settings className="h-6 w-6 text-brand-blue" />
          {t('nav_settings')}
        </h1>
        <p className="mt-1 text-sm text-ink-secondary dark:text-slate-300">
          Display preferences & live platform-level settings.
        </p>
      </div>

      <div className="grid grid-cols-1 gap-5 lg:grid-cols-2">
        <div className="rounded-2xl border border-slate-200/80 bg-white p-6 shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <h2 className="text-base font-bold text-ink-primary dark:text-white">Preferences</h2>
          <div className="mt-5 space-y-5">
            <div className="flex items-center justify-between">
              <div className="flex items-center gap-3">
                <Globe className="h-5 w-5 text-brand-cyan" />
                <div>
                  <p className="text-sm font-semibold text-ink-primary dark:text-white">{t('language')}</p>
                  <p className="text-xs text-ink-secondary dark:text-slate-300">English / தமிழ்</p>
                </div>
              </div>
              <div className="flex rounded-xl border border-slate-200 p-0.5 dark:border-slate-600">
                <button type="button" onClick={() => setLanguage('en')} className={`rounded-lg px-3 py-1.5 text-xs font-semibold ${language === 'en' ? 'bg-brand-blue text-white' : 'text-ink-secondary dark:text-slate-200'}`}>English</button>
                <button type="button" onClick={() => setLanguage('ta')} className={`rounded-lg px-3 py-1.5 text-xs font-semibold ${language === 'ta' ? 'bg-brand-blue text-white' : 'text-ink-secondary dark:text-slate-200'}`}>தமிழ்</button>
              </div>
            </div>

            <div className="flex items-center justify-between border-t border-slate-100 pt-5 dark:border-navy-border">
              <div className="flex items-center gap-3">
                {theme === 'light' ? <Sun className="h-5 w-5 text-amber-500" /> : <Moon className="h-5 w-5 text-blue-400" />}
                <div>
                  <p className="text-sm font-semibold text-ink-primary dark:text-white">Theme Mode</p>
                  <p className="text-xs text-ink-secondary dark:text-slate-300">{theme === 'light' ? t('theme_light') : t('theme_dark')}</p>
                </div>
              </div>
              <button type="button" onClick={toggleTheme} className="rounded-xl border border-slate-200 bg-slate-50 px-4 py-2 text-xs font-semibold text-ink-primary dark:border-slate-600 dark:bg-navy-deep dark:text-white">
                Switch to {theme === 'light' ? t('theme_dark') : t('theme_light')}
              </button>
            </div>

            <div className="flex items-center gap-3 rounded-xl bg-emerald-50/80 p-3.5 text-xs dark:bg-emerald-500/15">
              <ShieldCheck className="h-5 w-5 text-emerald-600 dark:text-emerald-400" />
              <div>
                <p className="font-semibold text-emerald-900 dark:text-emerald-200">Main Admin Session</p>
                <p className="text-emerald-800/80 dark:text-emerald-300/80">{userEmail}</p>
              </div>
            </div>
          </div>
        </div>

        <form onSubmit={handleSavePlatform} className="rounded-2xl border border-slate-200/80 bg-white p-6 shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <h2 className="text-base font-bold text-ink-primary dark:text-white">Platform Configuration</h2>
          <p className="mt-0.5 text-xs text-ink-secondary dark:text-slate-300">Saved in Supabase `platform_settings` (Main Admin only).</p>
          <div className="mt-4 space-y-3">
            <div>
              <label className="mb-1 block text-xs font-semibold text-ink-secondary dark:text-slate-300">Platform Name</label>
              <input type="text" value={platformName} onChange={(e) => setPlatformName(e.target.value)} className="w-full rounded-xl border border-slate-200 px-3 py-2 text-sm dark:border-slate-600 dark:bg-navy-deep dark:text-white" />
            </div>
            <div>
              <label className="mb-1 block text-xs font-semibold text-ink-secondary dark:text-slate-300">App Version</label>
              <input type="text" value={appVersion} onChange={(e) => setAppVersion(e.target.value)} className="w-full rounded-xl border border-slate-200 px-3 py-2 text-sm dark:border-slate-600 dark:bg-navy-deep dark:text-white" />
            </div>
            <label className="flex items-center justify-between rounded-xl border border-slate-200 p-3 text-xs font-semibold dark:border-slate-600">
              <span>Maintenance Mode</span>
              <input type="checkbox" checked={maintenanceMode} onChange={(e) => setMaintenanceMode(e.target.checked)} className="h-4 w-4 accent-brand-blue" />
            </label>
          </div>
          <button type="submit" disabled={saving} className="mt-4 inline-flex items-center gap-1.5 rounded-xl bg-brand-blue px-4 py-2 text-xs font-semibold text-white">
            <Save className="h-3.5 w-3.5" />
            {saving ? 'Saving...' : 'Save Settings'}
          </button>
        </form>
      </div>
    </div>
  );
};
