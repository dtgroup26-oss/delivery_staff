# Fresh & Safe Rider (Android)

The delivery-staff app for Fresh & Safe. Riders log in with the phone number and password set by the admin, go **Online**, get new orders as a loud full-screen offer with a countdown, accept or reject, and then work through each order: arrived at store, picked up, delivered (with the customer's 4-digit code if the setting is on) or could not deliver. While online the app shares the rider's location with the backend in the background.

Built with Expo SDK 58 + TypeScript + expo-router. Android only, installed as an APK (not on Play Store). The backend contract is in [`API.md`](./API.md) and the product plan in [`PLAN.md`](./PLAN.md).

## Features

| Screen | What it does |
|---|---|
| Login | Phone + password. Server address is built in (`extra.apiUrl`); development builds can change it under **Advanced**. Token kept in secure storage. Any `401` logs the rider out with the server's message. |
| Home | Big Online/Offline switch (`PUT /rider/duty`, shows the server's message if the admin has not enabled the rider), today's stats, active orders with status chips, pull to refresh, **Route plan** when there are 2+ orders. Warnings for: store closed / past closing time while online ("Go offline?"), documents expiring within 15 days or expired, new app version. |
| New order offer | Full-screen with countdown ring, store, customer area, distances, item count and amount. Accept / Reject (quick reason chips + "Other"). Loops a loud alert sound and vibrates until accepted, rejected or expired. "Already taken" (`409`) closes the offer with the server's message. |
| Order | Status actions in order, customer name / house / address / landmark, customer note, call customer / call store, items, map with the route for the next leg (distance, ETA, "approximate" flag) and **Navigate** (opens Google Maps). |
| Route plan | All stops numbered on the map in the suggested order with one **Navigate** button. |
| History | Past orders, infinite scroll. |
| Stats | Today / week / month: deliveries, delivery km, total km on duty, average minutes, rejected. |
| Profile | Name, phone, vehicle, store, documents, permission status, app version (and server, in development builds), Logout. |

How offers reach the phone:

1. **WebSocket** `/ws/rider` (logs in with the token as its first message) while the app is open (ping every 25 s, reconnects with backoff).
2. **Push notification** on the `offers` channel (loud, vibrates, tries to bypass Do Not Disturb). Tapping it opens the offer.
3. **Polling** `GET /rider/offers/current` every 10 s while online and the app is open, and when the app comes to the front.

Location: while online, a foreground service ("On duty – sharing location") sends points every `settings.location_interval_seconds` to `POST /rider/location`. When the network fails, points are queued on the phone and sent with the next batch (max 500 per request). It stops on Offline or Logout, or when the server answers `is_online: false`.

Going online: the app first checks the phone's Location switch ("Turn on location" message, then Android's own switch dialog), then the app permission (Android asks only if never granted). The "Allow all the time" explanation is shown once per install.

Navigation: **Navigate** opens Google Maps straight in turn-by-turn mode (two-wheeler mode for bikes and scooters): to the store before pickup, to the customer after. **Picked up** opens navigation to the customer automatically. Without Google Maps the web directions link opens.

New-order alert in the background: the socket and polling stop when the app is not on screen. With push set up (EAS project ID + Firebase), the server's push rings. Without working push, the background location task (every ~15 s while online) checks for an open offer and shows a local ringing notification with the admin's tone. The order value is not shown on offers or offer notifications.

Offer tone: the admin picks a built-in tone or uploads one in Admin → Delivery settings. An uploaded tone plays on the offer screen; notifications with the app closed use the chosen built-in tone (Android fixes a channel's sound when the app is built). New built-in tones need a new APK.

## Project layout

```
index.ts                 entry: defines the background location task, then starts expo-router
app.config.ts            app name, package, permissions, plugins, extra.apiUrl, EAS projectId, google-services
eas.json                 build profiles (development / preview / production, all APK)
assets/sounds/offer_alert.wav   classic alert sound (regenerate: npm run generate:sound)
assets/sounds/tone_*.wav        other built-in offer tones (bell, siren, beep, chime); copies in the website's public/tones
scripts/generate-alert-sound.js
src/app/                 screens (expo-router)
  _layout.tsx            providers + protected routes
  login.tsx  index.tsx (home)  order/[id].tsx  route-plan.tsx  history.tsx  stats.tsx  profile.tsx
src/context/             AuthContext (session, profile, location service) and LiveContext (WS, push, polling, offer modal)
src/components/          UI pieces, OfferModal, LeafletMap (OpenStreetMap in a WebView), UpdateGate
src/lib/                 api client, storage, location task + queue, notifications, WebSocket, alert sound, helpers
```

## Configuration

### Server address (`extra.apiUrl`)

The server the app talks to: `https://api.freshandsafeonline.com`. Release APKs always use the built-in address; only development builds show **Advanced** on the login screen to change it (saved on the phone). Enter the server root (for example `https://api.freshandsafeonline.com`). The app adds `/api/v1` itself. If you paste a URL that already ends in `/api/v1`, the app removes it.

Set it at build time with the `RIDER_API_URL` env var. `eas.json` sets `https://api.freshandsafeonline.com` for the `preview` and `production` profiles and `http://10.0.2.2:8000` (the local backend as seen from the Android emulator) for `development`. Without the env var the default is the production address.

Release APKs only allow **https** servers. Plain `http://` works only in development builds.

### EAS project ID (push notifications)

Expo push tokens need an EAS project ID.

1. `npx eas-cli@latest login` (the owner's free Expo account), then `npx eas-cli@latest init` in this folder.
2. `eas init` cannot edit `app.config.ts` automatically, so it prints the ID. Paste it into `EAS_PROJECT_ID` at the top of `app.config.ts` (or set the `EAS_PROJECT_ID` env var).

Without a project ID the app skips push registration. Offers still arrive by WebSocket and polling while the app is open, but **not when the phone is locked or the app is in the background**, so set this up before real use.

### Firebase `google-services.json` (needed for push in standalone builds)

Android push goes through Firebase Cloud Messaging:

1. Create a free Firebase project, then add an Android app with the package name **`com.freshandsafe.rider`**, then download `google-services.json`.
2. For local builds, put it in this folder (next to `app.config.ts`). It is gitignored. `app.config.ts` sets `android.googleServicesFile` only when the file exists.
3. For EAS Build, the gitignored file is not uploaded. Add it as an EAS environment variable of type **file** named `GOOGLE_SERVICES_JSON` (expo.dev → project → Environment variables, or `npx eas-cli@latest env:create --name GOOGLE_SERVICES_JSON --type file --value ./google-services.json --environment preview --environment production --visibility secret`). `app.config.ts` uses it when present.
4. Upload the FCM V1 service-account key to the Expo project (expo.dev → project → Credentials → Android → FCM V1), so Expo's push service can send to the phones.

## Running a development build

Background location, push and the alert channel do not work in Expo Go, so you need a **development build**:

- **Local** (needs Android Studio with an SDK + emulator or a USB phone): `npx expo run:android`, and then `npm start` for later sessions.
  - **Windows:** the native (C++) part of the build makes file paths longer than Windows' 260-character limit when the project sits in a deep folder. Build from a short path (for example a copy at `C:\fsr`), and after `npx expo prebuild` add this line inside `defaultConfig { … }` in `android/app/build.gradle`:
    `externalNativeBuild { cmake { arguments "-DCMAKE_OBJECT_PATH_MAX=240" } }`
    (it makes CMake shorten long object paths). On a PC with little free memory also set `org.gradle.workers.max=1` and `org.gradle.parallel=false` in `android/gradle.properties`. EAS cloud builds run on Linux and need none of this.
- **Cloud**: `npx eas-cli@latest build -p android --profile development`. Install the APK on the phone, then run `npm start` on the PC (same Wi-Fi) and open the project from the dev client.

Checks:

```bash
npx tsc --noEmit                    # typecheck
npx expo-doctor                     # dependency / config check
npx expo export --platform android  # bundle check (delete dist/ afterwards)
```

## Building the APK

```bash
npx eas-cli@latest build -p android --profile preview
```

(or `npm run build:apk`). Both `preview` and `production` build an installable **APK**. When the build finishes, EAS shows a download link and QR code. On the first build EAS offers to create the Android signing key. Let it, and keep using the same key, because Android only installs an update over the old app if both are signed with the same key.

For each new release, raise `version` (for example `1.0.1`) **and** `android.versionCode` (for example `2`) in `app.config.ts` before building.

## Installing on riders' phones

1. Open the APK link on the phone (or copy the file over) and tap it. When Android asks, **allow installing unknown apps** for the browser / file manager.
2. Open the app and log in.
3. When going online for the first time, grant:
   - **Location → "Allow all the time"** (Android sends you to Settings for this; without it location stops with the screen off).
   - **Notifications → Allow** (new order offers ring through notifications).
4. **Disable battery optimisation**: Settings → Apps → Fresh & Safe Rider → Battery → **Unrestricted / Don't optimise** (Profile screen → "Battery optimisation" opens the list). On Xiaomi / Oppo / Vivo / Realme / Samsung phones also allow **Autostart** and turn off "sleeping apps" for it, or the phone may kill the location service.
5. Optional: in Settings → Notifications → Fresh & Safe Rider → "New order offers", allow it to override Do Not Disturb.

## How app updates work

The app checks the version on every start and every time it comes back to the front (`GET /rider/me` → `app.latest_version`, `app.min_version`, `app.apk_url`):

- Installed version **below `min_version`**: a blocking "Update required" screen with **Download update**.
- Installed version **below `latest_version`**: a banner on Home that the rider can dismiss.

To release an update: build a new APK (higher `version` + `versionCode`, same signing key), upload it to the backend / any https download location, then in the admin's **Delivery settings** set the latest version, the APK URL and, if the old version must stop working, the minimum version. Riders tap **Download** and install the APK over the old app (data and login are kept).

## Notes / limits

- The map uses Leaflet + OpenStreetMap tiles loaded from the internet (unpkg + tile.openstreetmap.org). No Google Maps key is needed. Turn-by-turn navigation opens the Google Maps app.
- The app icon and splash are still the Expo defaults in `assets/`. Replace `icon.png`, `android-icon-*.png` and `splash-icon.png` with Fresh & Safe artwork (same sizes) before the first release build.
- iPhone is not supported (would need an Apple developer account).
