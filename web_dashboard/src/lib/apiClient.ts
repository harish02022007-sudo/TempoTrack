/**
 * TempoTrack React Admin — FastAPI JWT Client
 * - Access token stays strictly IN MEMORY (never localStorage).
 * - Refresh token lives in an HttpOnly, Secure cookie (sent via credentials: 'include').
 * - Signed, session-bound double-submit CSRF token sent via X-CSRF-Token header.
 */

const rawApiBase = (import.meta.env.VITE_API_BASE_URL as string | undefined)?.trim() ?? '';
export const API_BASE_URL = rawApiBase.replace(/\/+$/, '');
export const isFastApiEnabled = API_BASE_URL.length > 0;

let memoryAccessToken: string | null = null;
let refreshPromise: Promise<boolean> | null = null;

export interface FastApiUser {
  id: string;
  email: string;
  full_name: string;
  phone: string | null;
  role: 'main_admin' | 'driver';
  preferred_language: 'en' | 'ta';
  is_active: boolean;
  is_email_verified: boolean;
}

export interface FastApiAuthResponse {
  access_token: string;
  expires_in: number;
  user: FastApiUser;
}

function readCsrfCookie(): string {
  const match = document.cookie.match(/(?:^|;\s*)tt_csrf=([^;]+)/);
  return match ? decodeURIComponent(match[1]) : '';
}

export function setAccessToken(token: string | null): void {
  memoryAccessToken = token;
}

export function getAccessToken(): string | null {
  return memoryAccessToken;
}

async function refreshSingleFlight(): Promise<boolean> {
  if (refreshPromise) return refreshPromise;
  refreshPromise = (async () => {
    try {
      const res = await fetch(`${API_BASE_URL}/api/v1/auth/refresh`, {
        method: 'POST',
        credentials: 'include',
        headers: {
          'Content-Type': 'application/json',
          'X-CSRF-Token': readCsrfCookie(),
          'X-Client-Type': 'web',
        },
        body: JSON.stringify({}),
      });
      if (!res.ok) {
        memoryAccessToken = null;
        return false;
      }
      const data = (await res.json()) as FastApiAuthResponse;
      memoryAccessToken = data.access_token;
      return true;
    } catch {
      memoryAccessToken = null;
      return false;
    } finally {
      refreshPromise = null;
    }
  })();
  return refreshPromise;
}

export async function apiRequest<T>(
  path: string,
  options: RequestInit = {},
  retryOn401 = true
): Promise<T> {
  const method = (options.method ?? 'GET').toUpperCase();
  const headers: Record<string, string> = {
    'Content-Type': 'application/json',
    'X-Client-Type': 'web',
    ...(options.headers as Record<string, string> | undefined),
  };

  if (memoryAccessToken) {
    headers.Authorization = `Bearer ${memoryAccessToken}`;
  }
  if (method !== 'GET' && method !== 'HEAD') {
    const csrf = readCsrfCookie();
    if (csrf) headers['X-CSRF-Token'] = csrf;
  }

  const res = await fetch(`${API_BASE_URL}${path}`, {
    ...options,
    method,
    headers,
    credentials: 'include',
  });

  if (res.status === 401 && retryOn401 && !path.startsWith('/api/v1/auth/')) {
    const ok = await refreshSingleFlight();
    if (ok) {
      return apiRequest<T>(path, options, false);
    }
  }

  if (!res.ok) {
    let msg = `Request failed (${res.status})`;
    try {
      const errBody = (await res.json()) as { detail?: string };
      if (errBody.detail) msg = errBody.detail;
    } catch {
      // ignore non-JSON error bodies
    }
    throw new Error(msg);
  }
  return (await res.json()) as T;
}

export const fastApiAuth = {
  login: (identifier: string, password: string) =>
    apiRequest<FastApiAuthResponse>('/api/v1/auth/login', {
      method: 'POST',
      body: JSON.stringify({ identifier, password, device_info: 'Web Admin Portal' }),
    }).then((data) => {
      memoryAccessToken = data.access_token;
      return data;
    }),

  register: (fullName: string, email: string, password: string, preferredLanguage = 'en') =>
    apiRequest<{ message: string }>('/api/v1/auth/register', {
      method: 'POST',
      body: JSON.stringify({ full_name: fullName, email, password, preferred_language: preferredLanguage }),
    }),

  verifyOtp: (email: string, otp: string, purpose: 'verify_email' | 'reset_password' = 'verify_email') =>
    apiRequest<{ message: string; verified?: boolean }>('/api/v1/auth/verify-otp', {
      method: 'POST',
      body: JSON.stringify({ email, otp, purpose }),
    }),

  resendOtp: (email: string, purpose: 'verify_email' | 'reset_password' = 'verify_email') =>
    apiRequest<{ message: string }>('/api/v1/auth/resend-otp', {
      method: 'POST',
      body: JSON.stringify({ email, purpose }),
    }),

  forgotPassword: (email: string) =>
    apiRequest<{ message: string }>('/api/v1/auth/forgot-password', {
      method: 'POST',
      body: JSON.stringify({ email }),
    }),

  resetPassword: (email: string, otp: string, newPassword: string) =>
    apiRequest<{ message: string }>('/api/v1/auth/reset-password', {
      method: 'POST',
      body: JSON.stringify({ email, otp, new_password: newPassword }),
    }),

  me: () => apiRequest<FastApiUser>('/api/v1/auth/me'),

  refreshSession: refreshSingleFlight,

  logout: async () => {
    try {
      await apiRequest('/api/v1/auth/logout', { method: 'POST', body: JSON.stringify({}) }, false);
    } finally {
      memoryAccessToken = null;
    }
  },
};
