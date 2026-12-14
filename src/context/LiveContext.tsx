/**
 * Everything "live": the WebSocket, offer polling, push notifications and the offer modal.
 * Offers can arrive three ways (WS, push, polling every 10 s while online + foreground);
 * all of them end up in showOffer(), which de-duplicates by offer_id.
 */
import React, { createContext, useCallback, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { AppState, type AppStateStatus } from 'react-native';
import * as Notifications from 'expo-notifications';
import { router } from 'expo-router';
import { useAuth } from './AuthContext';
import { api, ApiError, errorMessage } from '../lib/api';
import { events } from '../lib/events';
import { liveSocket } from '../lib/liveSocket';
import {
  configureNotificationHandler,
  eventFromData,
  registerPushToken,
  setupAndroidChannels,
} from '../lib/notifications';
import type { LiveEvent, Offer } from '../lib/types';
import OfferModal from '../components/OfferModal';
import Toast from '../components/Toast';

const POLL_MS = 10000;

configureNotificationHandler();

interface ActiveOffer {
  offer: Offer;
  deadline: number; // epoch ms
}

interface LiveValue {
  checkOffer: () => Promise<void>;
  showToast: (msg: string) => void;
}

const LiveContext = createContext<LiveValue | null>(null);

function computeDeadline(o: Offer): number {
  const now = Date.now();
  const fromSeconds = typeof o.seconds_left === 'number' ? now + o.seconds_left * 1000 : NaN;
  const fromIso = o.expires_at ? new Date(o.expires_at).getTime() : NaN;
  if (isNaN(fromIso)) return isNaN(fromSeconds) ? now + (o.timeout_seconds || 60) * 1000 : fromSeconds;
  if (isNaN(fromSeconds)) return fromIso;
  // The phone clock may be off; trust seconds_left unless expires_at is earlier but still in the future
  // (e.g. a push notification that arrived late).
  return fromIso > now ? Math.min(fromIso, fromSeconds) : fromSeconds;
}

function looksLikeOffer(e: LiveEvent): boolean {
  return typeof e.offer_id === 'number' && typeof e.order_id === 'number' && (!!e.expires_at || typeof e.seconds_left === 'number');
}

export function LiveProvider({ children }: { children: React.ReactNode }) {
  const { status, profile } = useAuth();
  const signedIn = status === 'signedIn';
  const online = !!profile?.is_online;

  const [active, setActive] = useState<ActiveOffer | null>(null);
  const activeRef = useRef<ActiveOffer | null>(null);
  activeRef.current = active;
  const handled = useRef<Set<number>>(new Set()); // offers already accepted/rejected/expired here
  const [toast, setToast] = useState<string | null>(null);
  const [appState, setAppState] = useState<AppStateStatus>((AppState.currentState as AppStateStatus | null) ?? 'active');

  const showToast = useCallback((msg: string) => setToast(msg), []);
  const hideToast = useCallback(() => setToast(null), []);
  const responding = useRef(false); // accept/reject request in flight

  const showOffer = useCallback((offer: Offer) => {
    if (!offer || handled.current.has(offer.offer_id)) return;
    const deadline = computeDeadline(offer);
    if (deadline <= Date.now() + 500) return;
    const cur = activeRef.current;
    if (cur && cur.offer.offer_id === offer.offer_id) return;
    setActive({ offer, deadline });
  }, []);

  const closeOffer = useCallback((offerId: number, message?: string) => {
    handled.current.add(offerId);
    setActive((cur) => (cur && cur.offer.offer_id === offerId ? null : cur));
    if (message) setToast(message);
  }, []);

  const checkOffer = useCallback(async () => {
    try {
      const res = await api.currentOffer();
      if (res?.offer) {
        showOffer(res.offer);
      } else {
        // The server has no open offer for us: close a stale modal.
        const cur = activeRef.current;
        if (cur && !responding.current) closeOffer(cur.offer.offer_id, 'The offer is no longer available.');
      }
    } catch {
      // network hiccup: next poll retries
    }
  }, [showOffer, closeOffer]);

  // App foreground/background tracking.
  useEffect(() => {
    const sub = AppState.addEventListener('change', setAppState);
    return () => sub.remove();
  }, []);

  // Channels once at start.
  useEffect(() => {
    setupAndroidChannels().catch((e) => console.warn('channels', e));
  }, []);

  // Push token after login.
  useEffect(() => {
    if (signedIn) registerPushToken();
  }, [signedIn]);

  // WebSocket while signed in and the app is in front (Android suspends it in the background; push covers that).
  const foreground = appState === 'active';
  useEffect(() => {
    if (signedIn && foreground) {
      liveSocket.start();
      liveSocket.kick();
    } else {
      liveSocket.stop();
    }
  }, [signedIn, foreground]);

  useEffect(() => () => liveSocket.stop(), []);

  // Poll every 10 s while online and in front; check immediately on resume / going online.
  useEffect(() => {
    if (!signedIn || !online || !foreground) return;
    checkOffer();
    const t = setInterval(checkOffer, POLL_MS);
    return () => clearInterval(t);
  }, [signedIn, online, foreground, checkOffer]);

  // Live events (WS + foreground push).
  useEffect(() => {
    return events.on((e) => {
      const cur = activeRef.current;
      switch (e.type) {
        case 'new_offer':
          if (looksLikeOffer(e)) showOffer(e as unknown as Offer);
          else checkOffer();
          break;
        case 'offer_expired':
        case 'offer_cancelled': {
          const id = typeof e.offer_id === 'number' ? e.offer_id : cur?.offer.offer_id;
          if (cur && id === cur.offer.offer_id) {
            closeOffer(id, e.type === 'offer_expired' ? 'The offer expired.' : 'The offer was withdrawn.');
          } else if (typeof id === 'number') {
            handled.current.add(id);
          }
          break;
        }
        case 'order_cancelled':
        case 'order_removed': {
          const num = typeof e.order_number === 'string' ? ` ${e.order_number}` : '';
          const msg =
            typeof e.message === 'string'
              ? e.message
              : e.type === 'order_cancelled'
                ? `Order${num} was cancelled.`
                : `Order${num} was moved to another rider.`;
          setToast(msg);
          break;
        }
        case 'order_assigned': {
          const num = typeof e.order_number === 'string' ? ` ${e.order_number}` : '';
          setToast(`Order${num} assigned to you.`);
          break;
        }
        case 'order_ready': {
          const num = typeof e.order_number === 'string' ? ` ${e.order_number}` : '';
          setToast(`Order${num} is ready for pickup.`);
          break;
        }
      }
    });
  }, [showOffer, closeOffer, checkOffer]);

  // Notifications received while the app is open → same event bus.
  useEffect(() => {
    const sub = Notifications.addNotificationReceivedListener((n) => {
      const ev = eventFromData(n.request.content.data);
      if (ev) events.emit(ev);
    });
    return () => sub.remove();
  }, []);

  // Notification taps (including the one that launched the app).
  const handleResponse = useCallback(
    (response: Notifications.NotificationResponse) => {
      const ev = eventFromData(response.notification.request.content.data);
      if (!ev || ev.type === 'new_offer' || ev.type === 'offer_expired' || ev.type === 'offer_cancelled') {
        checkOffer();
        return;
      }
      events.emit({ type: 'orders_changed' });
      const orderId = Number(ev.order_id ?? ev.id);
      if (orderId && ev.type !== 'order_removed' && ev.type !== 'order_cancelled') {
        router.push({ pathname: '/order/[id]', params: { id: String(orderId) } });
      }
    },
    [checkOffer],
  );

  const lastHandledResponse = useRef<string | null>(null);
  useEffect(() => {
    if (!signedIn) return;
    const onResponse = (r: Notifications.NotificationResponse) => {
      const id = r.notification.request.identifier + ':' + r.actionIdentifier;
      if (lastHandledResponse.current === id) return;
      lastHandledResponse.current = id;
      // let the navigator mount first
      setTimeout(() => handleResponse(r), 300);
    };
    Notifications.getLastNotificationResponseAsync()
      .then((r) => {
        if (r) {
          onResponse(r);
          Notifications.clearLastNotificationResponseAsync().catch(() => undefined);
        }
      })
      .catch(() => undefined);
    const sub = Notifications.addNotificationResponseReceivedListener(onResponse);
    return () => sub.remove();
  }, [signedIn, handleResponse]);

  // Signed out: close everything.
  useEffect(() => {
    if (!signedIn) setActive(null);
  }, [signedIn]);

  const onAccept = useCallback(async () => {
    const cur = activeRef.current;
    if (!cur) return;
    const id = cur.offer.offer_id;
    responding.current = true;
    try {
      const order = await api.acceptOffer(id);
      closeOffer(id, `Order ${order.order_number || cur.offer.order_number} accepted.`);
      Notifications.dismissAllNotificationsAsync().catch(() => undefined);
      events.emit({ type: 'orders_changed' });
      router.push({ pathname: '/order/[id]', params: { id: String(order.id ?? cur.offer.order_id) } });
    } catch (e) {
      if (e instanceof ApiError && (e.status === 409 || e.status === 404 || e.status === 410)) {
        closeOffer(id, e.message || 'This order is no longer available.');
        events.emit({ type: 'orders_changed' });
        return;
      }
      throw new Error(errorMessage(e));
    } finally {
      responding.current = false;
    }
  }, [closeOffer]);

  const onReject = useCallback(
    async (reason: string) => {
      const cur = activeRef.current;
      if (!cur) return;
      const id = cur.offer.offer_id;
      responding.current = true;
      try {
        await api.rejectOffer(id, reason);
        closeOffer(id, 'Offer rejected.');
        Notifications.dismissAllNotificationsAsync().catch(() => undefined);
      } catch (e) {
        if (e instanceof ApiError && (e.status === 409 || e.status === 404 || e.status === 410)) {
          closeOffer(id, e.message);
          return;
        }
        throw new Error(errorMessage(e));
      } finally {
        responding.current = false;
      }
    },
    [closeOffer],
  );

  const onExpire = useCallback(() => {
    const cur = activeRef.current;
    if (cur) closeOffer(cur.offer.offer_id, 'The offer timed out.');
  }, [closeOffer]);

  const value = useMemo(() => ({ checkOffer, showToast }), [checkOffer, showToast]);

  return (
    <LiveContext.Provider value={value}>
      {children}
      {active && signedIn ? (
        <OfferModal
          key={active.offer.offer_id}
          offer={active.offer}
          deadline={active.deadline}
          onAccept={onAccept}
          onReject={onReject}
          onExpire={onExpire}
        />
      ) : null}
      <Toast message={toast} onHide={hideToast} />
    </LiveContext.Provider>
  );
}

export function useLive(): LiveValue {
  const ctx = useContext(LiveContext);
  if (!ctx) throw new Error('useLive outside LiveProvider');
  return ctx;
}
