import React, { createContext, useContext, useEffect, useRef, useState } from 'react';
import type { Language, NavPage, ThemeMode, UserRole } from '../types';
import { translate } from '../utils/translations';
import { isSupabaseConfigured, supabase } from '../lib/supabase';
import { fastApiAuth, isFastApiEnabled } from '../lib/apiClient';
import { fetchActiveBusiness, type ActiveBusiness } from '../services/dataService';
import { fetchUserPlatformRole } from '../services/mainAdminService';

interface ToastMessage {
  id: string;
  text: string;
  tone: 'info' | 'success' | 'warning';
}

interface AppContextValue {
  isAuthenticated: boolean;
  authInitializing: boolean;
  roleLoading: boolean;
  userRole: UserRole;
  userName: string;
  supabaseReady: boolean;
  authMode: 'fastapi' | 'supabase';
  activeBusiness: ActiveBusiness | null;
  lastRefreshedAt: Date;
  loginWithSupabase: (email: string, password: string) => Promise<void>;
  signUpWithSupabase: (email: string, password: string, fullName: string) => Promise<void>;
  logout: () => Promise<void>;
  userEmail: string;
  activePage: NavPage;
  setActivePage: (page: NavPage) => void;
  language: Language;
  setLanguage: (lang: Language) => void;
  theme: ThemeMode;
  toggleTheme: () => void;
  searchQuery: string;
  setSearchQuery: (q: string) => void;
  dateRange: string;
  setDateRange: (range: string) => void;
  sidebarCollapsed: boolean;
  setSidebarCollapsed: (v: boolean) => void;
  mobileMenuOpen: boolean;
  setMobileMenuOpen: (v: boolean) => void;
  t: (key: string) => string;
  notify: (text: string, tone?: ToastMessage['tone']) => void;
  toasts: ToastMessage[];
  dismissToast: (id: string) => void;
}

const AppContext = createContext<AppContextValue | undefined>(undefined);

export const AppProvider: React.FC<{ children: React.ReactNode }> = ({ children }) => {
  const [isAuthenticated, setIsAuthenticated] = useState(false);
  const [authInitializing, setAuthInitializing] = useState(true);
  const [roleLoading, setRoleLoading] = useState(false);
  // Default to least-privileged role until verified from public.profiles
  const [userRole, setUserRole] = useState<UserRole>('driver');
  const [userName, setUserName] = useState('');
  const [userEmail, setUserEmail] = useState('');
  const [activeBusiness, setActiveBusiness] = useState<ActiveBusiness | null>(null);
  const [lastRefreshedAt, setLastRefreshedAt] = useState<Date>(new Date());
  const [activePage, setActivePage] = useState<NavPage>('overview');
  const [language, setLanguageState] = useState<Language>(() => {
    const saved = localStorage.getItem('tt_lang');
    return saved === 'ta' ? 'ta' : 'en';
  });
  const [theme, setTheme] = useState<ThemeMode>(() => {
    const saved = localStorage.getItem('tt_theme');
    return saved === 'dark' ? 'dark' : 'light';
  });
  const [searchQuery, setSearchQuery] = useState('');
  const [dateRange, setDateRange] = useState('thisMonth');
  const [sidebarCollapsed, setSidebarCollapsed] = useState(false);
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);
  const [toasts, setToasts] = useState<ToastMessage[]>([]);
  const verifiedUserIdRef = useRef<string | null>(null);

  useEffect(() => {
    const root = document.documentElement;
    if (theme === 'dark') {
      root.classList.add('dark');
    } else {
      root.classList.remove('dark');
    }
    localStorage.setItem('tt_theme', theme);
  }, [theme]);

  const hydrateSession = async (userId: string, email: string) => {
    setUserEmail(email);
    setIsAuthenticated(true);
    setLastRefreshedAt(new Date());

    // Only show "Verifying Main Admin access..." ONCE per signed-in user,
    // never on browser tab-focus TOKEN_REFRESHED / SIGNED_IN events.
    const isAlreadyVerified = verifiedUserIdRef.current === userId;
    if (!isAlreadyVerified) {
      setRoleLoading(true);
    }
    try {
      const [role, biz] = await Promise.all([
        fetchUserPlatformRole(userId),
        fetchActiveBusiness(),
      ]);
      setUserRole(role === 'main_admin' ? 'main_admin' : 'driver');
      setActiveBusiness(biz);
      verifiedUserIdRef.current = userId;
    } finally {
      if (!isAlreadyVerified) {
        setRoleLoading(false);
      }
    }
  };

  useEffect(() => {
    if (isFastApiEnabled) {
      void (async () => {
        try {
          const refreshed = await fastApiAuth.refreshSession();
          if (!refreshed) return;
          const me = await fastApiAuth.me();
          setUserEmail(me.email);
          setUserName(me.full_name || '');
          setUserRole(me.role === 'main_admin' ? 'main_admin' : 'driver');
          setIsAuthenticated(true);
          setLastRefreshedAt(new Date());
          verifiedUserIdRef.current = me.id;
        } catch {
          setIsAuthenticated(false);
        } finally {
          setAuthInitializing(false);
        }
      })();
      return;
    }

    if (!supabase) {
      setAuthInitializing(false);
      return;
    }

    supabase.auth.getSession().then(async ({ data }) => {
      try {
        if (data.session?.user) {
          await hydrateSession(data.session.user.id, data.session.user.email ?? '');
        }
      } finally {
        setAuthInitializing(false);
      }
    });

    const { data: subscription } = supabase.auth.onAuthStateChange((event, session) => {
      if (event === 'SIGNED_OUT' || !session?.user) {
        verifiedUserIdRef.current = null;
        setIsAuthenticated(false);
        setUserRole('driver');
        setActiveBusiness(null);
        setUserEmail('');
      } else if (event === 'SIGNED_IN' || event === 'TOKEN_REFRESHED') {
        void hydrateSession(session.user.id, session.user.email ?? '');
      }
    });

    return () => {
      subscription.subscription.unsubscribe();
    };
  }, []);

  const setLanguage = (lang: Language) => {
    setLanguageState(lang);
    localStorage.setItem('tt_lang', lang);
  };

  const toggleTheme = () => setTheme((prev) => (prev === 'light' ? 'dark' : 'light'));

  const loginWithSupabase = async (email: string, password: string) => {
    if (isFastApiEnabled) {
      const data = await fastApiAuth.login(email, password);
      setActivePage('overview');
      setUserEmail(data.user.email);
      setUserName(data.user.full_name || '');
      setUserRole(data.user.role === 'main_admin' ? 'main_admin' : 'driver');
      setIsAuthenticated(true);
      setLastRefreshedAt(new Date());
      verifiedUserIdRef.current = data.user.id;
      return;
    }
    if (!supabase) {
      throw new Error('Supabase URL / ANON key not configured in web_dashboard/.env.local');
    }
    const { data, error } = await supabase.auth.signInWithPassword({ email, password });
    if (error) throw error;
    if (data.user) {
      setActivePage('overview');
      await hydrateSession(data.user.id, data.user.email ?? email);
    }
  };

  const signUpWithSupabase = async (
    email: string,
    password: string,
    fullName: string
  ) => {
    if (!supabase) {
      throw new Error('Supabase URL / ANON key not configured in web_dashboard/.env.local');
    }
    const { error } = await supabase.auth.signUp({
      email,
      password,
      options: { data: { full_name: fullName } },
    });
    if (error) throw error;
  };

  const logout = async () => {
    if (isFastApiEnabled) {
      await fastApiAuth.logout();
    } else if (supabase) {
      await supabase.auth.signOut();
    }
    verifiedUserIdRef.current = null;
    setIsAuthenticated(false);
    setUserRole('driver');
    setActiveBusiness(null);
    setUserEmail('');
    setMobileMenuOpen(false);
  };

  const dismissToast = (id: string) => {
    setToasts((prev) => prev.filter((item) => item.id !== id));
  };

  const notify = (text: string, tone: ToastMessage['tone'] = 'info') => {
    const id = `${Date.now()}-${Math.random().toString(36).slice(2, 6)}`;
    setToasts((prev) => [...prev, { id, text, tone }]);
    window.setTimeout(() => dismissToast(id), 3500);
  };

  const t = (key: string) => translate(language, key);

  return (
    <AppContext.Provider
      value={{
        isAuthenticated,
        authInitializing,
        roleLoading,
        userRole,
        userName,
        supabaseReady: isFastApiEnabled || isSupabaseConfigured,
        authMode: isFastApiEnabled ? 'fastapi' : 'supabase',
        activeBusiness,
        lastRefreshedAt,
        loginWithSupabase,
        signUpWithSupabase,
        logout,
        userEmail,
        activePage,
        setActivePage,
        language,
        setLanguage,
        theme,
        toggleTheme,
        searchQuery,
        setSearchQuery,
        dateRange,
        setDateRange,
        sidebarCollapsed,
        setSidebarCollapsed,
        mobileMenuOpen,
        setMobileMenuOpen,
        t,
        notify,
        toasts,
        dismissToast,
      }}
    >
      {children}
    </AppContext.Provider>
  );
};

export function useApp(): AppContextValue {
  const ctx = useContext(AppContext);
  if (!ctx) throw new Error('useApp must be used inside AppProvider');
  return ctx;
}
