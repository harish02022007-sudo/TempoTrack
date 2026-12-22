import React from 'react';
import {
  Activity,
  BarChart3,
  Building2,
  ChevronLeft,
  ChevronRight,
  Clock,
  CreditCard,
  Fuel,
  History,
  LayoutDashboard,
  LogOut,
  Megaphone,
  MessageSquare,
  RefreshCw,
  Settings,
  ShieldCheck,
  Truck,
  Users,
  Wrench,
  X,
} from 'lucide-react';
import type { NavPage, UserRole } from '../types';
import { useApp } from '../context/AppContext';

const allNavItems: {
  id: NavPage;
  icon: React.ComponentType<{ className?: string }>;
  labelKey: string;
  roles: UserRole[];
}[] = [
  { id: 'overview', icon: LayoutDashboard, labelKey: 'nav_overview', roles: ['main_admin', 'driver'] },
  { id: 'drivers', icon: Users, labelKey: 'nav_drivers', roles: ['main_admin'] },
  { id: 'vehicles', icon: Truck, labelKey: 'nav_vehicles', roles: ['main_admin'] },
  { id: 'trips', icon: Truck, labelKey: 'nav_trips', roles: ['main_admin', 'driver'] },
  { id: 'companies', icon: Building2, labelKey: 'nav_companies', roles: ['main_admin'] },
  { id: 'payments', icon: CreditCard, labelKey: 'nav_payments', roles: ['main_admin', 'driver'] },
  { id: 'fuel', icon: Fuel, labelKey: 'nav_fuel', roles: ['main_admin', 'driver'] },
  { id: 'expenses', icon: Wrench, labelKey: 'nav_expenses', roles: ['main_admin', 'driver'] },
  { id: 'reports', icon: BarChart3, labelKey: 'nav_reports', roles: ['main_admin'] },
  { id: 'activity', icon: Activity, labelKey: 'nav_activity', roles: ['main_admin'] },
  { id: 'sessions', icon: Clock, labelKey: 'nav_sessions', roles: ['main_admin'] },
  { id: 'audit', icon: History, labelKey: 'nav_audit', roles: ['main_admin'] },
  { id: 'sync', icon: RefreshCw, labelKey: 'nav_sync', roles: ['main_admin'] },
  { id: 'support', icon: MessageSquare, labelKey: 'nav_support', roles: ['main_admin'] },
  { id: 'announcements', icon: Megaphone, labelKey: 'nav_announcements', roles: ['main_admin'] },
  { id: 'settings', icon: Settings, labelKey: 'nav_settings', roles: ['main_admin'] },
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

  const visibleItems = allNavItems.filter((item) => item.roles.includes(userRole));

  const handleSelect = (page: NavPage) => {
    setActivePage(page);
    setMobileMenuOpen(false);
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
              <p className="truncate text-base font-bold tracking-tight text-white">
                {t('appName')}
              </p>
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

      {/* Role scope badge (strictly driven by database profiles.platform_role) */}
      {!sidebarCollapsed && (
        <div className="mx-3 mt-3 rounded-xl border border-white/10 bg-white/5 p-2.5">
          <div className="flex items-center gap-1.5 text-[11px] font-semibold text-cyan-300">
            <ShieldCheck className="h-3.5 w-3.5 shrink-0" />
            <span className="truncate">{t(`scope_${userRole}`)}</span>
          </div>
        </div>
      )}

      <nav className="flex-1 space-y-1 overflow-y-auto px-3 py-4">
        {visibleItems.map((item) => {
          const Icon = item.icon;
          const active = activePage === item.id;
          return (
            <button
              key={item.id}
              type="button"
              onClick={() => handleSelect(item.id)}
              title={sidebarCollapsed ? t(item.labelKey) : undefined}
              className={`group flex w-full items-center gap-3 rounded-xl px-3 py-2.5 text-sm font-medium transition-all ${
                active
                  ? 'bg-gradient-to-r from-brand-blue to-brand-electric text-white shadow-glow'
                  : 'text-slate-300 hover:bg-white/5 hover:text-white'
              } ${sidebarCollapsed ? 'justify-center px-2' : ''}`}
            >
              <Icon className={`h-5 w-5 shrink-0 ${active ? 'text-white' : 'text-slate-400 group-hover:text-cyan-300'}`} />
              {!sidebarCollapsed && <span className="truncate">{t(item.labelKey)}</span>}
            </button>
          );
        })}
      </nav>

      <div className="border-t border-white/10 p-3 space-y-2">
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
