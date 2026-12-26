# Fresh & Safe Rider (Android)

The delivery-staff app for Fresh & Safe, built with **Flutter**. Riders log in with the phone number and password set by the admin, go **Online**, get new orders as a loud full-screen offer with a countdown, accept or reject, and work through each order until it is delivered. While online the app shares the rider's location with the store.

Android only, installed as an APK (not on Play Store).

- [`FEATURES.md`](./FEATURES.md): every feature and screen
- [`API.md`](./API.md): how the app talks to the backend
- [`PLAN.md`](./PLAN.md): the product plan

The first version was written in React Native. It is still in the Git history: commit `ed61f5b`.

## Before giving the app to riders

| Step | Where | Needed for |
|---|---|---|
| 1. Put the new backend live | Live server | Logging in |
| 2. Create the signing key (below) | Your PC, once | Installing and updating the app |
| 3. Set up Firebase (below) | Firebase + live server | Reliable ringing with the app closed |
| 4. Try a full delivery on a real phone | A phone | Finding problems before riders do |

No Expo account is needed.

## 1. Set up the PC (once)

1. Install Flutter: https://docs.flutter.dev/get-started/install (Android). Made with Flutter 3.50.4.
2. In this folder run `flutter pub get`, then `flutter doctor` to see if anything is missing.

## 2. Signing key (once, then keep it forever)

Android only installs an update when it is signed with the **same key** as the installed app. If the key is lost, every rider must uninstall the app and install it again.

1. In this folder run this and answer the questions. Choose a strong password:

   ```powershell
   keytool -genkeypair -v -keystore android/rider-release.jks -alias rider -keyalg RSA -keysize 2048 -validity 10000
   ```

   (`keytool` comes with Java.)
2. Create the file `android/key.properties`:

   ```
   storeFile=rider-release.jks
   storePassword=YOUR_PASSWORD
   keyAlias=rider
   keyPassword=YOUR_PASSWORD
   ```
3. **Back up both files** somewhere safe outside this PC. They are private and Git ignores them.

Without `key.properties` the app is signed with a test key. That is fine for trying it out, but do not give that APK to riders: the real app cannot be installed over it.

## 3. Firebase (push notifications)

1. On https://console.firebase.google.com create a project, then add an **Android app** with the package name `com.freshandsafe.rider`.
2. Download `google-services.json` and put it in `android/app/`.
3. In Firebase open **Project settings → Service accounts → Generate new private key**. Rename the downloaded file to `firebase-service-account.json` and put it in the `backend` folder **on the live server**. Then restart the backend. The place can be changed with `FIREBASE_CREDENTIALS_FILE` in the backend's `.env`.
4. Build the app again (step 4).

Both files are private: never put them in Git or send them to anyone.

A closed or locked phone keeps ringing until the rider opens the order or the offer time (60 seconds) is over.

Without Firebase, orders still ring: while the rider is online, the location service looks for new offers about every 15 seconds. But if the phone stops that service to save battery, nothing rings, so set up Firebase before real use.

## 4. Build the APK

For every new release first raise `version:` in `pubspec.yaml`, both parts (for example `1.0.0+1` → `1.0.1+2`).

```powershell
flutter build apk --release --target-platform android-arm,android-arm64
```

The file is `build/app/outputs/flutter-apk/app-release.apk`.

## 5. Install on riders' phones

1. Open the APK on the phone and allow installing from this source when asked.
2. Log in and go online. Allow **Location → "Allow all the time"** and **Notifications**.
3. Profile → **Battery optimisation** → set the app to **Unrestricted / Don't optimise**. On Xiaomi, Oppo, Vivo, Realme and Samsung also allow **Autostart**.
4. Optional: in the phone's notification settings for the app, let "New order offers" override Do Not Disturb.

## Updating the app

Build a new APK with a higher version and the same signing key, upload it to an **https** address, then set the latest version and APK link in Admin → Delivery settings. Riders see a banner. If you also raise the minimum version, older apps are blocked until they update.

## For developers

```powershell
flutter analyze
```

```powershell
flutter test
```

```powershell
flutter run --dart-define=RIDER_API_URL=http://10.0.2.2:8000
```

The last one runs the app in an emulator against the local backend. Debug builds can also change the server under **Advanced** on the login screen. Release builds always use the built-in address and only https.

```
lib/main.dart        start, toast, update gate
lib/theme.dart       colours and sizes
lib/models.dart      data from the backend
lib/screens/         login, home, offer, order, route plan, history, stats, profile
lib/widgets/         buttons, cards, map, countdown, reason picker, update messages
lib/state/           AuthState (session, duty) and LiveState (offers, events, toasts)
lib/services/        api, storage, live socket, push, ring, location
  duty_service.dart  the Android service that shares the location; runs without the app open
assets/sounds/       ring tones for the offer screen; the copies in android/app/src/main/res/raw are
                     for notifications. A changed tone must be replaced in both places.
android/             Android project: permissions, icons, signing
```

The map uses OpenStreetMap's free public tiles. They are meant for light use: with many riders, move to a paid tile provider by changing the address in `lib/widgets/rider_map.dart`.
