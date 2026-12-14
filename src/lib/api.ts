import { getServerUrl, getToken } from './storage';
import { appVersion } from './version';
import type {
  History,
  LocationPoint,
  LocationResponse,
  LoginResponse,
  Offer,
  Order,
  Profile,
  Route,
  RoutePlan,
  Stats,
} from './types';

const TIMEOUT_MS = 20000;

export class ApiError extends Error {
  status: number;
  constructor(status: number, message: string) {
    super(message);
    this.status = status;
    this.name = 'ApiError';
  }
}

type UnauthorizedHandler = (message: string) => void;
let onUnauthorized: UnauthorizedHandler | null = null;

/** The auth context registers this so any 401 logs the rider out. */
export function setUnauthorizedHandler(fn: UnauthorizedHandler | null) {
  onUnauthorized = fn;
}

export async function apiBase(): Promise<string> {
  return `${await getServerUrl()}/api/v1`;
}

function extractDetail(body: unknown): string | null {
  if (!body || typeof body !== 'object') return null;
  const detail = (body as { detail?: unknown }).detail;
  if (typeof detail === 'string') return detail;
  // FastAPI validation errors: [{msg, loc, ...}]
  if (Array.isArray(detail) && detail.length) {
    const first = detail[0] as { msg?: string };
    if (first?.msg) return first.msg;
  }
  return null;
}

interface RequestOptions {
  method?: 'GET' | 'POST' | 'PUT' | 'DELETE';
  body?: unknown;
  auth?: boolean;
  timeoutMs?: number;
  /** don't trigger the global logout on 401 (used by the login call itself) */
  skipUnauthorizedHandler?: boolean;
}

export async function request<T>(path: string, opts: RequestOptions = {}): Promise<T> {
  const { method = 'GET', body, auth = true, timeoutMs = TIMEOUT_MS } = opts;
  const headers: Record<string, string> = { Accept: 'application/json' };
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  if (auth) {
    const token = await getToken();
    if (!token) {
      throw new ApiError(401, 'Please log in again.');
    }
    headers.Authorization = `Bearer ${token}`;
  }

  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  let res: Response;
  try {
    res = await fetch(`${await apiBase()}${path}`, {
      method,
      headers,
      body: body !== undefined ? JSON.stringify(body) : undefined,
      signal: controller.signal,
    });
  } catch (e) {
    const aborted = (e as Error)?.name === 'AbortError';
    throw new ApiError(
      0,
      aborted ? 'The server is taking too long. Check your internet.' : 'No connection to the server. Check your internet.',
    );
  } finally {
    clearTimeout(timer);
  }

  let data: unknown = null;
  const text = await res.text();
  if (text) {
    try {
      data = JSON.parse(text);
    } catch {
      data = null;
    }
  }

  if (!res.ok) {
    const message = extractDetail(data) || `Something went wrong (error ${res.status}).`;
    if (res.status === 401 && auth && !opts.skipUnauthorizedHandler) {
      onUnauthorized?.(message);
    }
    throw new ApiError(res.status, message);
  }
  return data as T;
}

export function errorMessage(e: unknown): string {
  if (e instanceof ApiError) return e.message;
  if (e instanceof Error) return e.message;
  return 'Something went wrong.';
}

const v = () => encodeURIComponent(appVersion());

export const api = {
  login: (phone: string, password: string) =>
    request<LoginResponse>('/rider/auth/login', {
      method: 'POST',
      auth: false,
      body: { phone, password, app_version: appVersion() },
    }),
  me: () => request<Profile>(`/rider/me?app_version=${v()}`),
  setPushToken: (token: string | null) =>
    request<{ ok: boolean }>('/rider/push-token', { method: 'PUT', body: { token } }),
  logout: () => request<{ ok: boolean }>('/rider/auth/logout', { method: 'POST', skipUnauthorizedHandler: true }),

  setDuty: (online: boolean) => request<Profile>('/rider/duty', { method: 'PUT', body: { online } }),
  sendLocation: (points: LocationPoint[]) =>
    request<LocationResponse>('/rider/location', { method: 'POST', body: { points } }),

  currentOffer: () => request<{ offer: Offer | null }>('/rider/offers/current'),
  acceptOffer: (offerId: number) => request<Order>(`/rider/offers/${offerId}/accept`, { method: 'POST' }),
  rejectOffer: (offerId: number, reason: string) =>
    request<{ ok: boolean }>(`/rider/offers/${offerId}/reject`, { method: 'POST', body: { reason } }),

  activeOrders: () => request<Order[]>('/rider/orders/active'),
  order: (id: number) => request<Order>(`/rider/orders/${id}`),
  orderRoute: (id: number) => request<Route>(`/rider/orders/${id}/route`),
  routePlan: () => request<RoutePlan>('/rider/route-plan'),
  arrived: (id: number) => request<Order>(`/rider/orders/${id}/arrived`, { method: 'POST' }),
  pickedUp: (id: number) => request<Order>(`/rider/orders/${id}/picked-up`, { method: 'POST' }),
  delivered: (id: number, otp: string | null) =>
    request<Order>(`/rider/orders/${id}/delivered`, { method: 'POST', body: { otp } }),
  failed: (id: number, reason: string) =>
    request<Order>(`/rider/orders/${id}/failed`, { method: 'POST', body: { reason } }),
  history: (page: number, limit = 20) => request<History>(`/rider/orders/history?page=${page}&limit=${limit}`),
  stats: () => request<Stats>('/rider/stats'),
};
