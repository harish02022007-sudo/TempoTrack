import React, { useState, useRef, useEffect } from 'react';
import { Bell, Calendar, Globe, LogOut, Menu, Moon, Search, Settings, Sun, X } from 'lucide-react';
import { useApp } from '../context/AppContext';

export const TopNav: React.FC = () => {
  const {
    language,
    setLanguage,
    theme,
    toggleTheme,
    searchQuery,
    setSearchQuery,
    dateRange,
    setDateRange,
    setMobileMenuOpen,
    setActivePage,
    logout,
    userEmail,
    userRole,
    t,
  } = useApp();

  const [mobileSearchOpen, setMobileSearchOpen] = useState(false);
  const [profileOpen, setProfileOpen] = useState(false);
  const profileRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const handleClickOutside = (event: MouseEvent) => {
      if (profileRef.current && !profileRef.current.contains(event.target as Node)) {
        setProfileOpen(false);
      }
    };
    document.addEventListener('mousedown', handleClickOutside);
    return () => document.removeEventListener('mousedown', handleClickOutside);
  }, []);

  const initials = (userEmail || 'U').slice(0, 2).toUpperCase();

  return (
    <header className="sticky top-0 z-30 border-b border-slate-200/80 bg-white/95 backdrop-blur-md dark:border-navy-border dark:bg-navy-surface/95">
      <div className="flex h-16 items-center justify-between gap-2 px-4 sm:gap-3 sm:px-6">
        <div className="flex min-w-0 flex-1 items-center gap-2 sm:gap-3">
          <button
            type="button"
            onClick={() => setMobileMenuOpen(true)}
            className="rounded-xl p-2 text-ink-secondary hover:bg-slate-100 dark:text-slate-200 dark:hover:bg-white/5 lg:hidden"
            aria-label="Open navigation menu"
          >
            <Menu className="h-5 w-5" />
          </button>

          <div className="relative hidden w-full max-w-md sm:block">
            <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" />
            <input
              type="text"
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              placeholder={t('searchPlaceholder')}
              className="w-full rounded-xl border border-slate-200 bg-slate-50 py-2 pl-9 pr-8 text-sm text-ink-primary placeholder:text-slate-400 focus:border-brand-blue focus:bg-white focus:outline-none focus:ring-2 focus:ring-brand-blue/20 dark:border-slate-600 dark:bg-navy-deep dark:text-white dark:focus:bg-navy-deep"
            />
            {searchQuery && (
              <button
                type="button"
                onClick={() => setSearchQuery('')}
                className="absolute right-2.5 top-1/2 -translate-y-1/2 rounded p-0.5 text-slate-400 hover:text-slate-200"
                aria-label="Clear search"
              >
                <X className="h-3.5 w-3.5" />
              </button>
            )}
          </div>

          <button
            type="button"
            onClick={() => setMobileSearchOpen((v) => !v)}
            className="rounded-xl border border-slate-200 bg-slate-50 p-2 text-ink-secondary dark:border-slate-600 dark:bg-navy-deep dark:text-slate-200 sm:hidden"
            aria-label="Toggle search"
          >
            <Search className="h-4 w-4" />
          </button>
        </div>

        <div className="flex items-center gap-1.5 sm:gap-2.5">
          <span className="hidden items-center gap-1.5 rounded-full bg-emerald-50 px-2.5 py-1 text-[11px] font-semibold text-emerald-700 ring-1 ring-emerald-200/80 dark:bg-emerald-500/20 dark:text-emerald-200 dark:ring-emerald-500/35 xl:inline-flex">
            <span className="h-1.5 w-1.5 rounded-full bg-emerald-500" />
            {t('liveSupabase')}
          </span>

          <div className="hidden items-center gap-1.5 rounded-xl border border-slate-200 bg-slate-50 px-2.5 py-1.5 text-xs font-medium text-ink-primary dark:border-slate-600 dark:bg-navy-deep dark:text-slate-100 md:flex">
            <Calendar className="h-3.5 w-3.5 text-brand-blue dark:text-brand-cyan" />
            <select
              value={dateRange}
              onChange={(e) => setDateRange(e.target.value)}
              className="bg-transparent text-xs font-medium focus:outline-none dark:text-slate-100"
              aria-label="Date range"
            >
              <option value="thisMonth">{t('dateRange_thisMonth')}</option>
              <option value="last3Months">{t('dateRange_last3Months')}</option>
              <option value="last6Months">{t('dateRange_last6Months')}</option>
              <option value="thisYear">{t('dateRange_thisYear')}</option>
            </select>
          </div>

          <button
            type="button"
            onClick={() => setLanguage(language === 'en' ? 'ta' : 'en')}
            className="inline-flex h-9 items-center gap-1.5 rounded-xl border border-slate-200 bg-slate-50 px-2.5 text-xs font-semibold text-ink-primary transition hover:border-brand-blue/50 dark:border-slate-600 dark:bg-navy-deep dark:text-slate-100"
          >
            <Globe className="h-3.5 w-3.5" />
            <span>{language === 'en' ? 'தமிழ்' : 'EN'}</span>
          </button>

          <button
            type="button"
            onClick={toggleTheme}
            className="flex h-9 w-9 items-center justify-center rounded-xl border border-slate-200 bg-slate-50 text-ink-secondary transition hover:border-brand-blue/50 dark:border-slate-600 dark:bg-navy-deep dark:text-slate-100"
            aria-label="Toggle dark mode"
          >
            {theme === 'light' ? <Moon className="h-4 w-4" /> : <Sun className="h-4 w-4" />}
          </button>

          <button
            type="button"
            onClick={() => setActivePage('overview')}
            className="flex h-9 w-9 items-center justify-center rounded-xl border border-slate-200 bg-slate-50 text-ink-secondary dark:border-slate-600 dark:bg-navy-deep dark:text-slate-100"
            aria-label="Overview"
          >
            <Bell className="h-4 w-4" />
          </button>

          <div ref={profileRef} className="relative border-l border-slate-200 pl-2 sm:pl-2.5 dark:border-navy-border">
            <button
              type="button"
              onClick={() => setProfileOpen((v) => !v)}
              className="flex items-center gap-2 rounded-xl p-1 transition hover:bg-slate-100 dark:hover:bg-white/5"
              aria-expanded={profileOpen}
              aria-label="Profile menu"
            >
              <div className="flex h-8 w-8 items-center justify-center rounded-full bg-gradient-to-br from-brand-blue to-brand-teal text-xs font-bold text-white shadow-sm">
                {initials}
              </div>
              <div className="hidden text-left xl:block">
                <p className="text-xs font-semibold leading-tight text-ink-primary dark:text-white">
                  {t(`role_${userRole}`)}
                </p>
                <p className="max-w-[130px] truncate text-[10px] text-ink-secondary dark:text-slate-300">
                  {userEmail}
                </p>
              </div>
            </button>

            {profileOpen && (
              <div className="absolute right-0 mt-2 w-56 overflow-hidden rounded-2xl border border-slate-200 bg-white p-1.5 shadow-xl dark:border-slate-700 dark:bg-navy-surface">
                <div className="border-b border-slate-100 px-3 py-2.5 dark:border-navy-border">
                  <p className="text-xs font-bold text-ink-primary dark:text-white">{t(`role_${userRole}`)}</p>
                  <p className="truncate text-[11px] text-ink-secondary dark:text-slate-300">{userEmail}</p>
                </div>
                {userRole !== 'driver' && (
                  <button
                    type="button"
                    onClick={() => {
                      setActivePage('settings');
                      setProfileOpen(false);
                    }}
                    className="mt-1 flex w-full items-center gap-2.5 rounded-xl px-3 py-2 text-xs font-medium text-ink-primary hover:bg-slate-100 dark:text-slate-100 dark:hover:bg-white/5"
                  >
                    <Settings className="h-4 w-4 text-brand-blue dark:text-brand-cyan" />
                    {t('nav_settings')}
                  </button>
                )}
                <button
                  type="button"
                  onClick={() => {
                    setProfileOpen(false);
                    void logout();
                  }}
                  className="flex w-full items-center gap-2.5 rounded-xl px-3 py-2 text-xs font-medium text-rose-600 hover:bg-rose-50 dark:text-rose-300 dark:hover:bg-rose-500/15"
                >
                  <LogOut className="h-4 w-4" />
                  {t('signOut')}
                </button>
              </div>
            )}
          </div>
        </div>
      </div>

      {mobileSearchOpen && (
        <div className="border-t border-slate-200/80 px-4 py-2.5 dark:border-navy-border sm:hidden">
          <div className="relative">
            <Search className="pointer-events-none absolute left-3 top-1/2 h-4 w-4 -translate-y-1/2 text-slate-400" />
            <input
              type="text"
              autoFocus
              value={searchQuery}
              onChange={(e) => setSearchQuery(e.target.value)}
              placeholder={t('searchPlaceholder')}
              className="w-full rounded-xl border border-slate-200 bg-slate-50 py-2 pl-9 pr-8 text-sm text-ink-primary focus:border-brand-blue focus:outline-none dark:border-slate-600 dark:bg-navy-deep dark:text-white"
            />
          </div>
        </div>
      )}
    </header>
  );
};
