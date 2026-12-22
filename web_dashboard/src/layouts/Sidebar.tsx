import React, { useEffect, useState } from 'react';
import {
  Activity,
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  Clock,
  CreditCard,
  Fuel,
  History,
  LayoutDashboard,
  LogOut,
  MessageSquare,
  RefreshCw,
  Settings,
  ShieldCheck,
  Truck,
  Users,
  Wallet,
  Wrench,
  X,
} from 'lucide-react';
import type { NavPage } from '../types';
import { useApp } from '../context/AppContext';

type GroupId = 'financial' | 'platform';

interface ChildNavItem {
  id: NavPage;
  icon: React.ComponentType<{ className?: string }>;
  label: string;
}

interface NavEntry {
  id: string;
  page?: NavPage;
  group?: GroupId;
  icon: React.ComponentType<{ className?: string }>;
  labelKey: string;
  fallbackLabel: string;
  children?: ChildNavItem[];
}

const adminNavEntries: NavEntry[] = [
  { id: 'overview', page: 'overview', icon: LayoutDashboard, labelKey: 'nav_overview', fallbackLabel: 'Overview' },
  { id: 'drivers', page: 'drivers', icon: Users, labelKey: 'nav_drivers', fallbackLabel: 'Driver Management' },
  { id: 'vehicles', page: 'vehicles', icon: Truck, labelKey: 'nav_vehicles', fallbackLabel: 'Vehicle Management' },
  { id: 'trips', page: 'trips', icon: Truck, labelKey: 'nav_trips', fallbackLabel: 'Trip Monitoring' },
  {
    id: 'financial',
    group: 'financial',
    icon: Wallet,
    labelKey: 'nav_financial',
    fallbackLabel: 'Financial Monitoring',
    children: [
      { id: 'payments', icon: CreditCard, label: 'Payments' },
      { id: 'fuel', icon: Fuel, label: 'Fuel Records' },
      { id: 'expenses', icon: Wrench, label: 'Expenses' },
    ],
  },
  {
    id: 'platform',
    group: 'platform',
    icon: Activity,
    labelKey: 'nav_platform',
    fallbackLabel: 'Platform Monitoring',
    children: [
      { id: 'activity', icon: Activity, label: 'User Activity' },
      { id: 'sessions', icon: Clock, label: 'Login Sessions' },
      { id: 'audit', icon: History, label: 'Audit History' },
      { id: 'sync', icon: RefreshCw, label: 'Sync Monitoring' },
    ],
  },
  { id: 'support', page: 'support', icon: MessageSquare, labelKey: 'nav_support_hub', fallbackLabel: 'Support & Announcements' },
  { id: 'settings', page: 'settings', icon: Settings, labelKey: 'nav_settings', fallbackLabel: 'Settings' },
];

export const Sidebar: React.FC = () => {
  const {
    activePage,
    setActivePage,
    userRole,
    sidebarCollapsed,
    setSidebarCollapsed,
    mobileMenuOpen,
    setMobileMenuOpen,
    logout,
    t,
  } = useApp();

  const [expandedGroups, setExpandedGroups] = useState<Record<GroupId, boolean>>({
    financial: false,
    platform: false,
  });

  // Automatically expand parent group when one of its child pages is active
  useEffect(() => {
    for (const entry of adminNavEntries) {
      if (entry.group && entry.children?.some((c) => c.id === activePage)) {
        setExpandedGroups((prev) => (prev[entry.group!] ? prev : { ...prev, [entry.group!]: true }));
      }
    }
  }, [activePage]);

  const handleSelect = (page: NavPage) => {
    setActivePage(page);
    setMobileMenuOpen(false);
  };

  const toggleGroup = (group: GroupId, firstChild: NavPage) => {
    if (sidebarCollapsed) {
      handleSelect(firstChild);
      return;
    }
    setExpandedGroups((prev) => ({ ...prev, [group]: !prev[group] }));
  };

  const resolveLabel = (entry: NavEntry) => {
    const translated = t(entry.labelKey);
    return translated === entry.labelKey ? entry.fallbackLabel : translated;
  };

  const sidebarContent = (
    <div className="flex h-full flex-col bg-navy-deep text-slate-300">
      <div className="flex h-16 items-center justify-between border-b border-white/10 px-4">
        <div className="flex items-center gap-3 overflow-hidden">
          <div className="flex h-9 w-9 shrink-0 items-center justify-center rounded-xl bg-gradient-to-br from-brand-blue via-brand-electric to-brand-cyan text-white shadow-glow">
            <Truck className="h-5 w-5" />
          </div>
          {!sidebarCollapsed && (
            <div className="min-w-0">
              <p className="truncate text-base font-bold tracking-tight text-white">{t('appName')}</p>
              <p className="truncate text-[10px] font-medium uppercase tracking-widest text-cyan-400">
                {t(`role_${userRole}`)}
              </p>
            </div>
          )}
        </div>
        <button
          type="button"
          onClick={() => setMobileMenuOpen(false)}
          className="rounded-lg p-1.5 text-slate-400 hover:bg-white/10 hover:text-white lg:hidden"
          aria-label="Close navigation menu"
        >
          <X className="h-5 w-5" />
        </button>
      </div>

      {!sidebarCollapsed && (
        <div className="mx-3 mt-3 rounded-xl border border-white/10 bg-white/5 p-2.5">
          <div className="flex items-center gap-1.5 text-[11px] font-semibold text-cyan-300">
            <ShieldCheck className="h-3.5 w-3.5 shrink-0" />
            <span className="truncate">{t(`scope_${userRole}`)}</span>
          </div>
        </div>
      )}

      <nav className="flex-1 space-y-1 overflow-y-auto px-3 py-4">
        {adminNavEntries.map((entry) => {
          const Icon = entry.icon;
          const label = resolveLabel(entry);

          if (entry.group && entry.children) {
            const isGroupActive = entry.children.some((c) => c.id === activePage);
            const isExpanded = expandedGroups[entry.group] && !sidebarCollapsed;

            return (
              <div key={entry.id} className="space-y-1">
                <button
                  type="button"
                  onClick={() => toggleGroup(entry.group!, entry.children![0].id)}
                  title={sidebarCollapsed ? label : undefined}
                  aria-expanded={isExpanded}
                  className={`group flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-sm font-medium transition-all ${
                    isGroupActive
                      ? 'bg-white/10 text-white'
                      : 'text-slate-300 hover:bg-white/5 hover:text-white'
                  } ${sidebarCollapsed ? 'justify-center px-2' : ''}`}
                >
                  <Icon className={`h-5 w-5 shrink-0 ${isGroupActive ? 'text-cyan-400' : 'text-slate-400 group-hover:text-cyan-300'}`} />
                  {!sidebarCollapsed && (
                    <>
                      <span className="flex-1 truncate text-left">{label}</span>
                      <ChevronDown className={`h-4 w-4 shrink-0 text-slate-400 transition-transform duration-200 ${isExpanded ? 'rotate-180' : ''}`} />
                    </>
                  )}
                </button>

                {isExpanded && (
                  <div className="ml-4 space-y-0.5 border-l border-white/10 pl-3">
                    {entry.children.map((child) => {
                      const ChildIcon = child.icon;
                      const childActive = activePage === child.id;
                      return (
                        <button
                          key={child.id}
                          type="button"
                          onClick={() => handleSelect(child.id)}
                          className={`flex w-full items-center gap-2.5 rounded-lg px-2.5 py-2 text-xs font-medium transition-all ${
                            childActive
                              ? 'bg-gradient-to-r from-brand-blue to-brand-electric text-white shadow-glow'
                              : 'text-slate-400 hover:bg-white/5 hover:text-white'
                          }`}
                        >
                          <ChildIcon className="h-4 w-4 shrink-0" />
                          <span className="truncate">{child.label}</span>
                        </button>
                      );
                    })}
                  </div>
                )}
              </div>
            );
          }

          const isActive =
            entry.id === 'support'
              ? activePage === 'support' || activePage === 'announcements'
              : activePage === entry.page;

          return (
            <button
              key={entry.id}
              type="button"
              onClick={() => entry.page && handleSelect(entry.page)}
              title={sidebarCollapsed ? label : undefined}
              className={`group flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-sm font-medium transition-all ${
                isActive
                  ? 'bg-gradient-to-r from-brand-blue to-brand-electric text-white shadow-glow'
                  : 'text-slate-300 hover:bg-white/5 hover:text-white'
              } ${sidebarCollapsed ? 'justify-center px-2' : ''}`}
            >
              <Icon className={`h-5 w-5 shrink-0 ${isActive ? 'text-white' : 'text-slate-400 group-hover:text-cyan-300'}`} />
              {!sidebarCollapsed && <span className="truncate">{label}</span>}
            </button>
          );
        })}
      </nav>

      <div className="space-y-2 border-t border-white/10 p-3">
        <button
          type="button"
          onClick={() => setSidebarCollapsed(!sidebarCollapsed)}
          className="hidden w-full items-center justify-center gap-2 rounded-xl px-3 py-2 text-xs font-medium text-slate-300 transition hover:bg-white/5 hover:text-white lg:flex"
          aria-label={sidebarCollapsed ? 'Expand sidebar' : 'Collapse sidebar'}
        >
          {sidebarCollapsed ? <ChevronRight className="h-4 w-4" /> : <ChevronLeft className="h-4 w-4" />}
          {!sidebarCollapsed && <span>{t('collapse')}</span>}
        </button>
        <button
          type="button"
          onClick={() => void logout()}
          className={`flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-sm font-medium text-slate-300 transition hover:bg-rose-500/15 hover:text-rose-300 ${
            sidebarCollapsed ? 'justify-center px-2' : ''
          }`}
        >
          <LogOut className="h-4 w-4 shrink-0" />
          {!sidebarCollapsed && <span>{t('signOut')}</span>}
        </button>
      </div>
    </div>
  );

  return (
    <>
      <aside className={`hidden shrink-0 border-r border-navy-border transition-all duration-200 lg:block ${sidebarCollapsed ? 'w-20' : 'w-64'}`}>
        <div className="sticky top-0 h-screen">{sidebarContent}</div>
      </aside>
      {mobileMenuOpen && (
        <div className="fixed inset-0 z-50 flex lg:hidden">
          <div className="fixed inset-0 bg-slate-950/60 backdrop-blur-sm" onClick={() => setMobileMenuOpen(false)} />
          <aside className="relative z-10 h-full w-64 shadow-2xl">{sidebarContent}</aside>
        </div>
      )}
    </>
  );
};
