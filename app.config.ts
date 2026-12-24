/// <reference types="node" />
import fs from 'fs';
import path from 'path';
import type { ExpoConfig, ConfigContext } from 'expo/config';

/**
 * Fresh & Safe Rider app config.
 *
 * - extra.apiUrl: default server URL shown on the login screen (riders can change it under "Advanced").
 *   Override at build time with the env var RIDER_API_URL.
 * - extra.eas.projectId: filled in by `eas init` (or set EAS_PROJECT_ID). Needed for Expo push tokens;
 *   without it the app skips push registration and relies on the WebSocket + polling.
 * - google-services.json (Firebase): put it in the project root to enable push notifications in
 *   standalone builds. It is only referenced when the file exists. Never commit it.
 */
// On EAS Build the gitignored file is not uploaded; store it as an EAS "file" environment variable
// named GOOGLE_SERVICES_JSON instead (its value is then a path on the build server).
const LOCAL_GOOGLE_SERVICES = './google-services.json';
const GOOGLE_SERVICES_FILE: string | undefined =
  process.env.GOOGLE_SERVICES_JSON && fs.existsSync(process.env.GOOGLE_SERVICES_JSON)
    ? process.env.GOOGLE_SERVICES_JSON
    : fs.existsSync(path.join(__dirname, LOCAL_GOOGLE_SERVICES))
      ? LOCAL_GOOGLE_SERVICES
      : undefined;

const BRAND = '#00b8d9';

// Paste the EAS project ID here after `npx eas-cli@latest init` (or set the EAS_PROJECT_ID env var).
const EAS_PROJECT_ID = '';

export default ({ config }: ConfigContext): ExpoConfig => {
  const projectId = process.env.EAS_PROJECT_ID || EAS_PROJECT_ID || undefined;

  return {
    ...config,
    name: 'Fresh & Safe Rider',
    slug: 'freshandsafe-rider',
    scheme: 'freshandsaferider',
    version: '1.0.0',
    orientation: 'portrait',
    icon: './assets/icon.png',
    userInterfaceStyle: 'light',
    ios: {
      supportsTablet: false,
      bundleIdentifier: 'com.freshandsafe.rider',
    },
    android: {
      package: 'com.freshandsafe.rider',
      versionCode: 1,
      adaptiveIcon: {
        backgroundColor: '#FFFFFF',
        foregroundImage: './assets/android-icon-foreground.png',
        backgroundImage: './assets/android-icon-background.png',
        monochromeImage: './assets/android-icon-monochrome.png',
      },
      predictiveBackGestureEnabled: false,
      permissions: [
        'ACCESS_COARSE_LOCATION',
        'ACCESS_FINE_LOCATION',
        'ACCESS_BACKGROUND_LOCATION',
        'FOREGROUND_SERVICE',
        'FOREGROUND_SERVICE_LOCATION',
        'POST_NOTIFICATIONS',
        'VIBRATE',
        'WAKE_LOCK',
        'RECEIVE_BOOT_COMPLETED',
        'ACCESS_NOTIFICATION_POLICY',
      ],
      blockedPermissions: ['android.permission.RECORD_AUDIO'],
      ...(GOOGLE_SERVICES_FILE ? { googleServicesFile: GOOGLE_SERVICES_FILE } : {}),
    },
    plugins: [
      'expo-router',
      'expo-status-bar',
      [
        'expo-splash-screen',
        {
          image: './assets/splash-icon.png',
          imageWidth: 200,
          resizeMode: 'contain',
          backgroundColor: '#ffffff',
        },
      ],
      'expo-secure-store',
      [
        'expo-location',
        {
          locationAlwaysAndWhenInUsePermission:
            'Fresh & Safe Rider shares your location with the store while you are on duty, so orders can be assigned to you.',
          isAndroidBackgroundLocationEnabled: true,
          isAndroidForegroundServiceEnabled: true,
          androidForegroundServiceIcon: './assets/android-icon-monochrome.png',
        },
      ],
      [
        'expo-notifications',
        {
          icon: './assets/android-icon-monochrome.png',
          color: BRAND,
          sounds: [
            './assets/sounds/offer_alert.wav',
            './assets/sounds/tone_bell.wav',
            './assets/sounds/tone_siren.wav',
            './assets/sounds/tone_beep.wav',
            './assets/sounds/tone_chime.wav',
          ],
          defaultChannel: 'orders',
        },
      ],
      [
        'expo-audio',
        {
          microphonePermission: false,
          recordAudioAndroid: false,
          enableBackgroundPlayback: true,
        },
      ],
    ],
    experiments: {
      typedRoutes: false,
    },
    extra: {
      ...config.extra,
      apiUrl: process.env.RIDER_API_URL || config.extra?.apiUrl || 'https://api.freshandsafeonline.com',
      ...(projectId || config.extra?.eas?.projectId
        ? { eas: { ...config.extra?.eas, projectId: projectId || config.extra?.eas?.projectId } }
        : {}),
    },
  };
};
