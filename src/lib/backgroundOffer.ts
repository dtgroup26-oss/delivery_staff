/**
 * New-order alert while the app is in the background, without relying on push.
 *
 * The live socket and polling stop when the app leaves the screen, and push notifications need
 * Firebase and can be delayed or blocked by phone battery savers. The background location task
 * already runs every few seconds while the rider is on duty, so it also asks the server for an
 * open offer and shows a local ringing notification (on the channel of the admin's tone).
 * Each offer is announced once. Tapping it opens the app, which shows the offer screen.
 */
import { AppState } from 'react-native';
import AsyncStorage from '@react-native-async-storage/async-storage';
import { api } from './api';

const NOTIFIED_KEY = 'bg_offer_notified';
const TONE_KEY = 'offer_tone';
const PUSH_KEY = 'push_registered'; // same as PUSH_REGISTERED_KEY in notifications.ts (not imported: see below)
const MIN_GAP_MS = 8000; // the location task can fire in bursts: at most one server check per 8 s

let lastCheck = 0;
let checking = false;

/** Called whenever the profile loads, so the background task knows the admin's tone. */
export async function rememberOfferTone(tone?: string | null) {
  await AsyncStorage.setItem(TONE_KEY, tone || 'classic');
}

export async function checkOfferInBackground(): Promise<void> {
  if (AppState.currentState === 'active') return; // the offer screen handles it
  if (checking || Date.now() - lastCheck < MIN_GAP_MS) return;
  checking = true;
  lastCheck = Date.now();
  try {
    if ((await AsyncStorage.getItem(PUSH_KEY)) === '1') return;
    const offer = (await api.currentOffer())?.offer;
    if (!offer || (await AsyncStorage.getItem(NOTIFIED_KEY)) === String(offer.offer_id)) return;
    // loaded here, not at the top: this file is imported by the location task before the app starts,
    // and loading expo-notifications that early breaks start-up
    const Notifications = require('expo-notifications') as typeof import('expo-notifications');
    const { offerChannelFor } = require('./notifications') as typeof import('./notifications');
    await Notifications.scheduleNotificationAsync({
      content: {
        title: 'New order: tap to accept',
        body: `${offer.order_number} · ${offer.customer_area || 'Delivery'}`,
        data: { type: 'new_offer', offer_id: offer.offer_id, order_id: offer.order_id },
        priority: Notifications.AndroidNotificationPriority.MAX,
      },
      trigger: { channelId: offerChannelFor(await AsyncStorage.getItem(TONE_KEY)) },
    });
    // marked only once shown, so a failed attempt is retried on the next location update
    await AsyncStorage.setItem(NOTIFIED_KEY, String(offer.offer_id));
  } catch (e) {
    // offline or logged out: the next location update tries again
    console.warn('Background offer check failed', e);
  } finally {
    checking = false;
  }
}
