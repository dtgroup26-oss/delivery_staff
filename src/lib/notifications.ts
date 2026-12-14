import { Platform } from 'react-native';
import * as Notifications from 'expo-notifications';
import * as Device from 'expo-device';
import Constants from 'expo-constants';
import { api } from './api';
import type { LiveEvent } from './types';
import AsyncStorage from '@react-native-async-storage/async-storage';

/** Read by backgroundOffer.ts: with working push the server's push rings, so the local fallback stays quiet. */
export const PUSH_REGISTERED_KEY = 'push_registered';
import { colors } from '../theme';

export const OFFERS_CHANNEL = 'offers';
export const ORDERS_CHANNEL = 'orders';
export const ALERT_SOUND = 'offer_alert.wav';
/** One offer channel per built-in tone: Android fixes a channel's sound when it is created. Server: offer_channel(). */
const OFFER_TONE_CHANNELS: { id: string; sound: string; label: string }[] = [
  { id: OFFERS_CHANNEL, sound: ALERT_SOUND, label: 'classic' },
  { id: 'offers_bell', sound: 'tone_bell.wav', label: 'bell' },
  { id: 'offers_siren', sound: 'tone_siren.wav', label: 'siren' },
  { id: 'offers_beep', sound: 'tone_beep.wav', label: 'beep' },
  { id: 'offers_chime', sound: 'tone_chime.wav', label: 'chime' },
];

/**
 * Push payloads carry the live event in `data`. API.md only says "with the event in data", so
 * accept the common shapes: {type: ...}, {event: "new_offer", ...}, or {event: {type, ...}}.
 */
export function eventFromData(data: unknown): LiveEvent | null {
  if (!data || typeof data !== 'object') return null;
  const d = data as Record<string, unknown>;
  if (typeof d.type === 'string') return d as LiveEvent;
  if (d.event && typeof d.event === 'object' && typeof (d.event as LiveEvent).type === 'string') {
    return d.event as LiveEvent;
  }
  if (typeof d.event === 'string') return { ...d, type: d.event } as LiveEvent;
  if (typeof d.data === 'string') {
    try {
      return eventFromData(JSON.parse(d.data));
    } catch {
      return null;
    }
  }
  return null;
}

export function configureNotificationHandler() {
  Notifications.setNotificationHandler({
    handleNotification: async (n) => {
      const ev = eventFromData(n.request.content.data);
      // While the app is open the offer modal rings itself, so don't double-alert.
      const isOffer = ev?.type === 'new_offer';
      return {
        shouldShowBanner: !isOffer,
        shouldShowList: true,
        shouldPlaySound: !isOffer,
        shouldSetBadge: false,
      };
    },
  });
}

/** Channel for an offer notification with the admin's built-in tone (unknown names use the classic one). */
export function offerChannelFor(tone?: string | null): string {
  return OFFER_TONE_CHANNELS.find((c) => c.label === tone)?.id ?? OFFERS_CHANNEL;
}

export async function setupAndroidChannels() {
  if (Platform.OS !== 'android') return;
  for (const ch of OFFER_TONE_CHANNELS) {
    await Notifications.setNotificationChannelAsync(ch.id, {
      name: ch.id === OFFERS_CHANNEL ? 'New order offers' : `New order offers (${ch.label} tone)`,
      description: 'Rings loudly when a new order is offered to you. The store picks the tone.',
      importance: Notifications.AndroidImportance.MAX,
      sound: ch.sound,
      vibrationPattern: [0, 800, 400, 800, 400, 800],
      enableVibrate: true,
      bypassDnd: true,
      lockscreenVisibility: Notifications.AndroidNotificationVisibility.PUBLIC,
      lightColor: colors.brand,
      audioAttributes: {
        usage: Notifications.AndroidAudioUsage.NOTIFICATION_RINGTONE,
        contentType: Notifications.AndroidAudioContentType.SONIFICATION,
      },
    });
  }
  await Notifications.setNotificationChannelAsync(ORDERS_CHANNEL, {
    name: 'Order updates',
    description: 'Order ready, reassigned, cancelled and other updates',
    importance: Notifications.AndroidImportance.HIGH,
    // no 'sound' key: Android uses the phone's default notification sound ('default' is treated as a missing custom file)
    vibrationPattern: [0, 300, 200, 300],
    enableVibrate: true,
    lockscreenVisibility: Notifications.AndroidNotificationVisibility.PUBLIC,
    lightColor: colors.brand,
  });
}

export async function ensureNotificationPermission(): Promise<boolean> {
  const current = await Notifications.getPermissionsAsync();
  if (current.granted) return true;
  const req = await Notifications.requestPermissionsAsync();
  return req.granted;
}

function easProjectId(): string | undefined {
  const fromExtra = (Constants.expoConfig?.extra as { eas?: { projectId?: string } } | undefined)?.eas?.projectId;
  return fromExtra || Constants.easConfig?.projectId || undefined;
}

/**
 * Register the Expo push token with the backend. Skips quietly (WebSocket + polling still work)
 * when there is no EAS projectId, on emulators without Play services, or without permission.
 */
export async function registerPushToken(): Promise<string | null> {
  try {
    const granted = await ensureNotificationPermission();
    if (!granted) return null;
    const projectId = easProjectId();
    if (!projectId) {
      console.log('No EAS projectId in config: skipping push token registration');
      return null;
    }
    if (!Device.isDevice) return null;
    const { data: token } = await Notifications.getExpoPushTokenAsync({ projectId });
    await api.setPushToken(token);
    await AsyncStorage.setItem(PUSH_REGISTERED_KEY, '1');
    return token;
  } catch (e) {
    console.warn('Push token registration failed', e);
    await AsyncStorage.removeItem(PUSH_REGISTERED_KEY).catch(() => undefined);
    return null;
  }
}
