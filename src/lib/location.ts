/**
 * Background location while the rider is on duty.
 *
 * expo-location delivers points to a TaskManager task (also when the app is in the
 * background or the screen is off, thanks to the Android foreground service). Every
 * batch is appended to a queue in AsyncStorage and the queue is flushed to
 * POST /rider/location (max 500 points per request). Failed sends stay queued and go
 * with the next batch.
 *
 * This module must be imported at app start (see index.ts) so the task is defined
 * before Android delivers locations to a headless JS runtime.
 */
import AsyncStorage from '@react-native-async-storage/async-storage';
import * as Location from 'expo-location';
import * as TaskManager from 'expo-task-manager';
import { api, ApiError } from './api';
import { checkOfferInBackground } from './backgroundOffer';
import { setLogoutMessage, setToken } from './storage';
import type { LocationPoint } from './types';
import { colors } from '../theme';

export const LOCATION_TASK = 'fs-rider-location';
const QUEUE_KEY = 'rider_location_queue';
const MAX_BATCH = 500;
const MAX_QUEUE = 5000; // ~20 h at 15 s; oldest points are dropped beyond this

let flushing = false;

async function readQueue(): Promise<LocationPoint[]> {
  try {
    const raw = await AsyncStorage.getItem(QUEUE_KEY);
    const arr = raw ? (JSON.parse(raw) as LocationPoint[]) : [];
    return Array.isArray(arr) ? arr : [];
  } catch {
    return [];
  }
}

async function writeQueue(points: LocationPoint[]) {
  if (points.length) await AsyncStorage.setItem(QUEUE_KEY, JSON.stringify(points));
  else await AsyncStorage.removeItem(QUEUE_KEY);
}

export async function queuedPointCount(): Promise<number> {
  return (await readQueue()).length;
}

export async function clearLocationQueue() {
  await AsyncStorage.removeItem(QUEUE_KEY);
}

function toPoint(l: Location.LocationObject): LocationPoint {
  return {
    lat: l.coords.latitude,
    lng: l.coords.longitude,
    accuracy: l.coords.accuracy ?? null,
    speed: l.coords.speed != null && l.coords.speed >= 0 ? l.coords.speed : null,
    recorded_at: new Date(l.timestamp).toISOString(),
  };
}

async function enqueue(points: LocationPoint[]) {
  if (!points.length) return;
  let queue = await readQueue();
  queue = queue.concat(points);
  if (queue.length > MAX_QUEUE) queue = queue.slice(queue.length - MAX_QUEUE);
  await writeQueue(queue);
}

/** Send queued points in batches of 500. Safe to call from anywhere; concurrent calls are ignored. */
export async function flushLocationQueue(): Promise<void> {
  if (flushing) return;
  flushing = true;
  try {
    for (let round = 0; round < 10; round++) {
      const queue = await readQueue();
      if (!queue.length) return;
      const batch = queue.slice(0, MAX_BATCH);
      let res;
      try {
        res = await api.sendLocation(batch);
      } catch (e) {
        if (e instanceof ApiError && e.status === 401) {
          // Logged out on the server (password reset / deactivated). Stop sharing location;
          // the UI shows the login screen with this message next time it is opened.
          await stopLocationUpdates();
          await clearLocationQueue();
          await setToken(null);
          await setLogoutMessage(e.message);
          return;
        }
        if (e instanceof ApiError && (e.status === 400 || e.status === 422)) {
          // The server refuses this batch (bad data). Drop it so it does not block the queue forever.
          await writeQueue((await readQueue()).slice(batch.length));
          continue;
        }
        return; // network / server error: keep points, retry with the next batch
      }
      // Remove only the points we sent (new points may have been queued meanwhile).
      const latest = await readQueue();
      await writeQueue(latest.slice(batch.length));
      if (res && res.is_online === false) {
        // Admin (or the server) put the rider offline: stop the service.
        await stopLocationUpdates();
        return;
      }
    }
  } finally {
    flushing = false;
  }
}

TaskManager.defineTask<{ locations: Location.LocationObject[] }>(LOCATION_TASK, async ({ data, error }) => {
  if (error) {
    console.warn('Location task error', error.message);
    return;
  }
  const locations = data?.locations ?? [];
  await enqueue(locations.map(toPoint));
  await flushLocationQueue();
  // app in the background: ring for a new offer even without push (see backgroundOffer.ts)
  await checkOfferInBackground();
});

export async function isTrackingLocation(): Promise<boolean> {
  try {
    return await Location.hasStartedLocationUpdatesAsync(LOCATION_TASK);
  } catch {
    return false;
  }
}

export interface PermissionResult {
  foreground: boolean;
  background: boolean;
}

export async function getLocationPermissions(): Promise<PermissionResult> {
  const fg = await Location.getForegroundPermissionsAsync();
  const bg = await Location.getBackgroundPermissionsAsync();
  return { foreground: fg.granted, background: bg.granted };
}

/** Asks for "while using the app" only; background is asked separately after the app explains why. */
export async function requestLocationPermissions(): Promise<PermissionResult> {
  let fg = await Location.getForegroundPermissionsAsync();
  if (!fg.granted) fg = await Location.requestForegroundPermissionsAsync();
  if (!fg.granted) return { foreground: false, background: false };
  const bg = await Location.getBackgroundPermissionsAsync();
  return { foreground: true, background: bg.granted };
}

const BG_ASKED_KEY = 'bg_location_asked';

/** True once the rider has seen the "Allow all the time" question (so going online does not ask again). */
export async function backgroundAskDone(): Promise<boolean> {
  return (await AsyncStorage.getItem(BG_ASKED_KEY)) === '1';
}

export async function markBackgroundAsked(): Promise<void> {
  await AsyncStorage.setItem(BG_ASKED_KEY, '1');
}

/** Opens Android's "Allow all the time" page for this app. Call only after explaining why. */
export async function requestBackgroundLocation(): Promise<boolean> {
  await markBackgroundAsked();
  try {
    return (await Location.requestBackgroundPermissionsAsync()).granted;
  } catch {
    return false;
  }
}

/** Phone-wide Location switch. If it is off, Android's "turn on location" dialog is shown once. */
export async function ensureLocationServices(): Promise<boolean> {
  if (await Location.hasServicesEnabledAsync()) return true;
  try {
    await Location.enableNetworkProviderAsync();
  } catch {
    // rider said no, or the dialog is not available
  }
  return Location.hasServicesEnabledAsync();
}

export async function locationServicesOn(): Promise<boolean> {
  return Location.hasServicesEnabledAsync().catch(() => true);
}

/** Start (or restart with a new interval) the foreground-service location updates. */
export async function startLocationUpdates(intervalSeconds: number): Promise<void> {
  const interval = Math.max(5, Math.round(intervalSeconds || 15)) * 1000;
  if (await isTrackingLocation()) {
    await Location.stopLocationUpdatesAsync(LOCATION_TASK);
  }
  await Location.startLocationUpdatesAsync(LOCATION_TASK, {
    accuracy: Location.Accuracy.High,
    timeInterval: interval,
    distanceInterval: 0,
    deferredUpdatesInterval: interval,
    mayShowUserSettingsDialog: true,
    pausesUpdatesAutomatically: false,
    foregroundService: {
      notificationTitle: 'On duty – sharing location',
      notificationBody: 'Fresh & Safe can send you orders. Go offline in the app to stop.',
      notificationColor: colors.brand,
      killServiceOnDestroy: false,
    },
  });
}

export async function stopLocationUpdates(): Promise<void> {
  try {
    if (await Location.hasStartedLocationUpdatesAsync(LOCATION_TASK)) {
      await Location.stopLocationUpdatesAsync(LOCATION_TASK);
    }
  } catch (e) {
    console.warn('stopLocationUpdates failed', e);
  }
}

/** Best-effort current position for the map (foreground only). */
export async function currentPosition(): Promise<{ lat: number; lng: number } | null> {
  try {
    const perm = await Location.getForegroundPermissionsAsync();
    if (!perm.granted) return null;
    // Location switched off: getCurrentPositionAsync would pop the system dialog on every screen load
    if (!(await Location.hasServicesEnabledAsync())) return null;
    const last = await Location.getLastKnownPositionAsync({ maxAge: 60000 });
    const pos = last ?? (await Location.getCurrentPositionAsync({ accuracy: Location.Accuracy.Balanced }));
    return { lat: pos.coords.latitude, lng: pos.coords.longitude };
  } catch {
    return null;
  }
}
