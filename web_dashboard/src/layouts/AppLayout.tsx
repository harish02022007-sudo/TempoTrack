import React from 'react';
import { Sidebar } from './Sidebar';
import { TopNav } from './TopNav';
import { ToastContainer } from '../components/ui/ToastContainer';

export const AppLayout: React.FC<{ children: React.ReactNode }> = ({ children }) => (
  <div className="flex min-h-screen bg-surface-light dark:bg-navy-deep">
    <Sidebar />
    <div className="flex min-w-0 flex-1 flex-col">
      <TopNav />
      <main className="mx-auto w-full max-w-[1440px] flex-1 px-4 py-6 sm:px-6 lg:px-8">
        {children}
      </main>
    </div>
    <ToastContainer />
  </div>
);
