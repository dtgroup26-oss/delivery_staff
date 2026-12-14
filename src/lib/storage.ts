import AsyncStorage from '@react-native-async-storage/async-storage';
import * as SecureStore from 'expo-secure-store';
import Constants from 'expo-constants';

const TOKEN_KEY = 'rider_token';
const SERVER_KEY = 'rider_server_url';
const LOGOUT_MSG_KEY = 'rider_logout_message';

export function defaultServerUrl(): string {
  const extra = Constants.expoConfig?.extra as { apiUrl?: string } | undefined;
  return normalizeServerUrl(extra?.apiUrl || 'https://api.freshandsafeonline.com');
}

/**
 * The rider types the server root (e.g. https://api.freshandsafeonline.com). If they paste the full
 * API base (…/api/v1) we strip it, so both forms work.
 */
export function normalizeServerUrl(url: string): string {
  let u = url.trim();
  if (!u) return u;
  if (!/^https?:\/\//i.test(u)) u = `https://${u}`;
  u = u.replace(/\/+$/, '');
  u = u.replace(/\/api\/v1$/i, '');
  return u.replace(/\/+$/, '');
}

let cachedServer: string | null = null;
let cachedToken: string | null | undefined;

export async function getServerUrl(): Promise<string> {
  if (cachedServer) return cachedServer;
  // Release builds always use the built-in server address
  const saved = __DEV__ ? await AsyncStorage.getItem(SERVER_KEY) : null;
  cachedServer = saved ? normalizeServerUrl(saved) : defaultServerUrl();
  return cachedServer;
}

export async function setServerUrl(url: string): Promise<void> {
  cachedServer = normalizeServerUrl(url);
  await AsyncStorage.setItem(SERVER_KEY, cachedServer);
}

export async function getToken(): Promise<string | null> {
  if (cachedToken !== undefined) return cachedToken;
  try {
    cachedToken = await SecureStore.getItemAsync(TOKEN_KEY);
  } catch {
    cachedToken = null;
  }
  return cachedToken;
}

export async function setToken(token: string | null): Promise<void> {
  cachedToken = token;
  if (token) await SecureStore.setItemAsync(TOKEN_KEY, token);
  else await SecureStore.deleteItemAsync(TOKEN_KEY);
}

/** A message shown on the login screen after a forced logout (e.g. 401 in the background task). */
export async function setLogoutMessage(msg: string | null) {
  if (msg) await AsyncStorage.setItem(LOGOUT_MSG_KEY, msg);
  else await AsyncStorage.removeItem(LOGOUT_MSG_KEY);
}

export async function takeLogoutMessage(): Promise<string | null> {
  const msg = await AsyncStorage.getItem(LOGOUT_MSG_KEY);
  if (msg) await AsyncStorage.removeItem(LOGOUT_MSG_KEY);
  return msg;
}
