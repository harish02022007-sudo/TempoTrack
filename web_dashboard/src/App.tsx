import React from 'react';
import { AppProvider, useApp } from './context/AppContext';
import { AppLayout } from './layouts/AppLayout';
import { LoginPage } from './pages/LoginPage';
import { OverviewPage } from './pages/OverviewPage';
import { TripsPage } from './pages/TripsPage';
import { CompaniesPage } from './pages/CompaniesPage';
import { PaymentsPage } from './pages/PaymentsPage';
import { FuelPage } from './pages/FuelPage';
import { ExpensesPage } from './pages/ExpensesPage';
import { ReportsPage } from './pages/ReportsPage';
import { SettingsPage } from './pages/SettingsPage';
import {
  ActivityPage,
  AnnouncementsPage,
  AuditHistoryPage,
  DriversPage,
  SessionsPage,
  SupportPage,
  SyncStatusPage,
} from './pages/AdminSectionPages';
import {
  FastApiActivityPage,
  FastApiAuditPage,
  FastApiDriversPage,
  FastApiExpensesPage,
  FastApiFuelPage,
  FastApiPaymentsPage,
  FastApiSessionsPage,
  FastApiSyncPage,
  FastApiTripsPage,
} from './pages/FastApiAdminPages';
import { FastApiFeedbackPage } from './pages/FastApiFeedbackPage';
import { SplashOverlay } from './components/SplashOverlay';

const DashboardRouter: React.FC = () => {
  const { isAuthenticated, authInitializing, roleLoading, userRole, authMode, logout, activePage } = useApp();
  const isFastApi = authMode === 'fastapi';

  // Wait for initial session check before deciding between Login vs Dashboard
  // so LoginPage never flashes on page refresh.
  if (authInitializing) {
    return (
      <div className="min-h-screen bg-gradient-to-br from-[#071327] via-[#0e2a5c] to-[#1d4ed8]" />
    );
  }

  if (!isAuthenticated) {
    return <LoginPage />;
  }

  if (roleLoading) {
    return (
      <div className="flex min-h-screen items-center justify-center bg-surface-light text-sm font-semibold text-ink-secondary dark:bg-navy-deep dark:text-slate-200">
        Verifying Main Admin access...
      </div>
    );
  }

  // Strictly block non-Admin accounts from using the Web Admin Portal
  if (userRole !== 'main_admin') {
    return (
      <div className="flex min-h-screen items-center justify-center bg-surface-light p-6 dark:bg-navy-deep">
        <div className="w-full max-w-md rounded-2xl border border-slate-200 bg-white p-8 text-center shadow-soft dark:border-navy-border dark:bg-navy-surface">
          <h1 className="text-xl font-bold text-ink-primary dark:text-white">
            Web Portal Is for Main Admin Only
          </h1>
          <p className="mt-2 text-sm text-ink-secondary dark:text-slate-300">
            Your account is a <strong>Driver</strong> account. Please sign in using the <strong>TempoTrack Android app</strong> to record trips, payments, diesel purchases, and expenses.
          </p>
          <button
            type="button"
            onClick={() => void logout()}
            className="mt-6 w-full rounded-xl bg-brand-blue px-4 py-2.5 text-sm font-semibold text-white"
          >
            Sign Out
          </button>
        </div>
      </div>
    );
  }

  const renderPage = () => {
    switch (activePage) {
      case 'overview':
        return <OverviewPage />;
      case 'drivers':
        return isFastApi ? <FastApiDriversPage /> : <DriversPage />;
      case 'trips':
        return isFastApi ? <FastApiTripsPage /> : <TripsPage />;
      case 'companies':
        return <CompaniesPage />;
      case 'payments':
        return isFastApi ? <FastApiPaymentsPage /> : <PaymentsPage />;
      case 'fuel':
        return isFastApi ? <FastApiFuelPage /> : <FuelPage />;
      case 'expenses':
        return isFastApi ? <FastApiExpensesPage /> : <ExpensesPage />;
      case 'reports':
        return <ReportsPage />;
      case 'activity':
        return isFastApi ? <FastApiActivityPage /> : <ActivityPage />;
      case 'sessions':
        return isFastApi ? <FastApiSessionsPage /> : <SessionsPage />;
      case 'audit':
        return isFastApi ? <FastApiAuditPage /> : <AuditHistoryPage />;
      case 'sync':
        return isFastApi ? <FastApiSyncPage /> : <SyncStatusPage />;
      case 'support':
      case 'announcements':
        return isFastApi ? (
          <FastApiFeedbackPage />
        ) : (
          <div className="space-y-8">
            <SupportPage />
            <AnnouncementsPage />
          </div>
        );
      case 'settings':
        return <SettingsPage />;
    }
  };

  return <AppLayout>{renderPage()}</AppLayout>;
};

export function App() {
  return (
    <AppProvider>
      <SplashOverlay />
      <DashboardRouter />
    </AppProvider>
  );
}

export default App;
