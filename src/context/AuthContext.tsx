import React, { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { rememberOfferTone } from '../lib/backgroundOffer';
import { AppState } from 'react-native';
import { api, ApiError, setUnauthorizedHandler } from '../lib/api';
import { getToken, setServerUrl, setToken, takeLogoutMessage } from '../lib/storage';
import {
  clearLocationQueue,
  flushLocationQueue,
  getLocationPermissions,
  isTrackingLocation,
  startLocationUpdates,
  stopLocationUpdates,
} from '../lib/location';
import { liveSocket } from '../lib/liveSocket';
import type { Profile } from '../lib/types';

type Status = 'loading' | 'signedOut' | 'signedIn';

interface AuthValue {
  status: Status;
  profile: Profile | null;
  /** message for the login screen (e.g. "Your session ended") */
  loginMessage: string | null;
  clearLoginMessage: () => void;
  login: (serverUrl: string, phone: string, password: string) => Promise<void>;
  logout: (message?: string | null) => Promise<void>;
  refreshProfile: () => Promise<Profile | null>;
  setProfile: (p: Profile) => void;
}

const AuthContext = createContext<AuthValue | null>(null);

export function AuthProvider({ children }: { children: React.ReactNode }) {
  const [status, setStatus] = useState<Status>('loading');
  const [profile, setProfileState] = useState<Profile | null>(null);
  const [loginMessage, setLoginMessage] = useState<string | null>(null);
  const loggingOut = useRef(false);

  const clearLocal = useCallback(async (message: string | null) => {
    liveSocket.stop();
    await stopLocationUpdates();
    await clearLocationQueue();
    await setToken(null);
    setProfileState(null);
    setLoginMessage(message);
    setStatus('signedOut');
  }, []);

  const logout = useCallback(
    async (message: string | null = null) => {
      if (loggingOut.current) return;
      loggingOut.current = true;
      try {
        // Send remaining points first, then tell the server (goes offline, clears push token).
        await flushLocationQueue().catch(() => undefined);
        try {
          await api.logout();
        } catch {
          // offline or token already invalid: log out locally anyway
        }
        await clearLocal(message);
      } finally {
        loggingOut.current = false;
      }
    },
    [clearLocal],
  );

  // Any 401 from the API → back to login with the server's message.
  useEffect(() => {
    setUnauthorizedHandler((msg) => {
      if (loggingOut.current) return;
      loggingOut.current = true;
      clearLocal(msg || 'Your session has ended. Please log in again.').finally(() => {
        loggingOut.current = false;
      });
    });
    return () => setUnauthorizedHandler(null);
  }, [clearLocal]);

  const refreshProfile = useCallback(async () => {
    try {
      const p = await api.me();
      setProfileState(p);
      return p;
    } catch (e) {
      if (e instanceof ApiError && e.status === 401) return null;
      return null;
    }
  }, []);

  // Startup: restore the session.
  useEffect(() => {
    (async () => {
      const bgMessage = await takeLogoutMessage(); // set by the background location task on 401
      const token = await getToken();
      if (!token) {
        setLoginMessage(bgMessage);
        setStatus('signedOut');
        return;
      }
      try {
        const p = await api.me();
        setProfileState(p);
        setStatus('signedIn');
      } catch (e) {
        if (e instanceof ApiError && e.status === 401) return; // handler already logged out
        // Offline at startup: keep the session; screens will retry.
        setStatus('signedIn');
      }
    })();
  }, []);

  // Refresh the profile when the app returns to the foreground (also re-checks updates, outlet hours, …).
  useEffect(() => {
    const sub = AppState.addEventListener('change', async (s) => {
      if (s !== 'active' || status !== 'signedIn') return;
      if (!(await getToken())) {
        // the background task logged us out
        const msg = await takeLogoutMessage();
        await clearLocal(msg || 'Your session has ended. Please log in again.');
        return;
      }
      refreshProfile();
      flushLocationQueue().catch(() => undefined);
    });
    return () => sub.remove();
  }, [status, refreshProfile, clearLocal]);

  // The background offer alert needs the admin's tone when the app is not running.
  const offerTone = profile?.settings?.offer_tone;
  useEffect(() => {
    if (profile) rememberOfferTone(offerTone).catch(() => undefined);
  }, [profile, offerTone]);

  // Keep the location service in step with the duty status from the server.
  const online = profile?.is_online ?? false;
  const interval = profile?.settings?.location_interval_seconds ?? 15;
  const lastInterval = useRef<number | null>(null);
  useEffect(() => {
    if (status !== 'signedIn' || !profile) return;
    (async () => {
      if (online) {
        const perms = await getLocationPermissions();
        if (!perms.foreground) {
          // On duty without location permission (e.g. revoked in Settings): go off duty rather than take
          // orders without GPS. Going online again asks for the permission.
          try {
            setProfileState(await api.setDuty(false));
          } catch (e) {
            console.warn('Could not go offline without location', e);
          }
          return;
        }
        const running = await isTrackingLocation();
        if (!running || lastInterval.current !== interval) {
          try {
            await startLocationUpdates(interval);
            lastInterval.current = interval;
          } catch (e) {
            console.warn('Could not start location updates', e);
          }
        }
      } else {
        lastInterval.current = null;
        await flushLocationQueue().catch(() => undefined);
        await stopLocationUpdates();
      }
    })();
  }, [status, online, interval, profile]);

  const login = useCallback(async (serverUrl: string, phone: string, password: string) => {
    await setServerUrl(serverUrl);
    const res = await api.login(phone.trim(), password);
    await setToken(res.access_token);
    setProfileState(res.rider);
    setLoginMessage(null);
    setStatus('signedIn');
  }, []);

  const value = useMemo<AuthValue>(
    () => ({
      status,
      profile,
      loginMessage,
      clearLoginMessage: () => setLoginMessage(null),
      login,
      logout,
      refreshProfile,
      setProfile: setProfileState,
    }),
    [status, profile, loginMessage, login, logout, refreshProfile],
  );

  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export function useAuth(): AuthValue {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error('useAuth outside AuthProvider');
  return ctx;
}
