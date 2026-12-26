# Fresh & Safe Rider: features and UI

Everything the rider app does, screen by screen. This was written from the original React Native app and is the
checklist the Flutter app was built against. The backend contract is in [API.md](API.md).

- **Who uses it:** delivery staff. Accounts are created by the admin; there is no sign-up in the app.
- **Platform:** Android only, installed as an APK (not on the Play Store). Portrait, light theme.
- **App ID:** `com.freshandsafe.rider`

## 1. Look and feel

| Item | Value |
|---|---|
| Brand | `#00B8D9`, dark `#0090AB`, light `#E0F7FB` |
| Text | `#0F1B24`, muted `#4A5A66`, grey `#8A99A5` |
| Background / card / border | `#F4F7F9` / `#FFFFFF` / `#D5DEE4` |
| Success / light | `#12805C` / `#E3F6EE` |
| Warning / light | `#B45F00` / `#FFF2DC` |
| Danger / light | `#C62828` / `#FDE8E8` |
| Corner radius | 8, 12, 18 |
| Spacing | 4, 8, 12, 16, 24 |
| Text sizes | 14, 16, 18, 22, 28 |

- **App bar:** brand colour with bold dark text. The login screen has none.
- **Buttons:** 52 high (big 64, small 40). Styles: primary, secondary, success, danger, outline. They show a spinner while working.
- **Shared parts:** card, status chip, banner (warning, danger, info; optional action and close), error text, bottom sheet, toast (4 seconds, tap to hide).
- **Icon:** fish emblem. **Splash:** full Fresh & Safe logo on white.

## 2. Screens

### Login
- Brand panel "Fresh & Safe / Rider", phone number, password with Show/Hide, **Log in**.
- Shows why the rider was logged out, if they were ("Your session has ended…").
- Footer: "Forgot your password? Ask your admin to reset it." and the app version.
- Development builds only: **Advanced → Server address**, with reset to default.

### Home
- App update banner.
- **ONLINE / OFFLINE** card with a large switch.
- Banners: phone location is off (**Turn on**), store closed or past closing time (**Go offline**, can be dismissed), documents expired or expiring within 15 days.
- Today: deliveries, delivery km, average time.
- Buttons: History, Stats, Profile. **Route plan** appears with 2 or more active orders.
- Active order cards: number, status chip, store, customer and area, items, amount, distance. Pull to refresh.

### New order offer (full screen, over everything)
- Countdown ring, red for the last 10 seconds.
- Item count, store name and address, "You → store" km, customer area, "Store → customer" km.
- The order value is deliberately **not** shown.
- Everything fits on one screen: Accept (green) and Reject (red) are always visible without scrolling.
- **Accept**, or **Reject** with a reason: Too far, Vehicle problem, Carrying other orders, Taking a break, Low fuel / charge, Other.
- Rings (at the phone's alarm volume, also on silent) and vibrates in a loop until accepted, rejected or timed out.
- If the order was already taken, it closes with the server's message.

### Order
- Status chip, amount, payment.
- Map with store (S), customer (C), rider and route; distance, time, "Approximate (straight line)" when needed; **Navigate**.
- Before pickup: **Arrived at store**, whether the store says it is ready, **Picked up** (only when the server allows it).
- After pickup: **Delivered**, **Could not deliver**.
- Delivered asks for the customer's 4-digit code when that setting is on, otherwise a confirmation.
- Could not deliver reasons: Customer not answering, Customer not at address, Wrong / incomplete address, Customer refused order, Vehicle breakdown, Other.
- Customer (name, house, address, landmark, note, **Call customer**), store (**Call store**), items, details (distances and times).
- Closes with a message if the order is cancelled or moved to another rider.

### Route plan
- Map with numbered stops in the suggested order, total distance and time, **Navigate all stops**, list of stops (tap to open the order), **Refresh**.

### History
- Past orders, 20 at a time, loading more on scroll. Pull to refresh.

### My stats
- Today, this week, this month: deliveries, delivery km, total km on duty, average time, rejected.

### Profile
- Name, phone, vehicle, store, status; documents with expiry dates.
- Phone settings: location permission, waiting location points, shortcuts to app settings and battery optimisation.
- App version and latest version (server address in development builds). **Log out**, with confirmation.

### Update required
- Replaces the whole app when the version is below the admin's minimum version, with **Download update**. Only `https` links open.

## 3. Behaviour

### Login and session
- The token is kept in encrypted storage. A `401` from the server logs the rider out and shows the server's message.
- With no internet at start-up, the session is kept.
- Logging out sends any waiting GPS points, goes offline and forgets the push token.

### Going online
1. Phone location switch must be on.
2. Location permission is required.
3. "Allow all the time" is explained and asked once per install, right after going online (so a phone with little memory does not close the app before it is online).
4. Notification permission is asked.

Going offline with active orders asks for confirmation. If the location permission is removed while online, the app goes offline.

### Background location
- While online, a foreground service ("On duty – sharing location") sends the position every `location_interval_seconds` (default 15, minimum 5), also with the screen off or the app closed.
- Without internet, points are saved on the phone (up to 5,000) and sent later, at most 500 at a time.
- It stops on going offline, on logout, or when the server says the rider is offline.

### How new orders arrive
1. **Live connection** `/ws/rider` while the app is open: ping every 25 s, reconnects with increasing waits, stops on code 4401.
2. **Push notification**, also when the phone is locked. It keeps ringing and vibrating until the rider opens it or the offer time (60 seconds) is over.
3. **Check every 10 s** while online with the app open.
4. **Check from the location service** when the app is in the background, in case a push did not arrive. It also stops the ringing when an offer is withdrawn.

The same offer only starts ringing once.

### Alerts
- Five built-in tones: classic, bell, siren, beep, chime. The admin picks one, or uploads one.
- An uploaded tone plays on the offer screen. If it does not load within 4 seconds, the built-in tone plays.
- One notification channel per tone (`offers`, `offers_bell`, `offers_siren`, `offers_beep`, `offers_chime`) and one for order updates (`orders`).

### Navigation
- **Navigate** opens Google Maps turn-by-turn, in two-wheeler mode for bikes and scooters: to the store before pickup, to the customer after.
- **Picked up** starts navigation to the customer by itself. Without Google Maps, the web link opens.

### Security
- Release builds always use the built-in `https` server address.
- The token is sent as the first live message, never in the web address.
