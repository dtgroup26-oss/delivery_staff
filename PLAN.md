# Fresh & Safe – Delivery Staff App: Plan

> **Update, December 2026:** the app was moved from React Native (Expo) to **Flutter**, and push goes straight through Firebase, without Expo. Where this plan names Expo or React Native, see [`README.md`](./README.md) instead.

Status: **v3 approved** (admin-managed hours + popup). Web work on branch `feature/delivery_staff`; app repo `dtgroup26-oss/delivery_staff`.

## 1. What already exists (found in `FreshandSafe/`)

| Area | Already there |
|---|---|
| Backend | FastAPI + PostgreSQL + Redis + Celery + APScheduler, JWT auth with token `type` (user / outlet) |
| Riders | `DeliveryStaff` table (outlet, name, phone, vehicle, documents, `is_online`, `last_latitude/longitude` "for the rider app") |
| Orders | Status flow `confirmed → preparing → ready_for_pickup → out_for_delivery → delivered / cancelled`, `assigned_staff_id`, `assigned_at`, `picked_up_at`, `delivery_otp`, `delivery_distance_km` |
| Admin web | Delivery staff page, delivery settings page, order detail with "change rider" |
| Outlet web | Riders page (availability), order actions (choose rider when sending out) |
| Maps | Leaflet + OpenStreetMap on the website (no Google key in use) |
| Payments | Online only (Razorpay) → **no cash collection** needed in the app |

So the app plugs into the existing backend; no new server is needed.

## 2. Order flow with the app

```
Customer pays ──► order CONFIRMED
                     │
                     ▼
         Is the outlet open now? (outlet hours, see section 3A)
           │ yes                         │ no (closed / night / holiday)
           │                             ▼
           │                Order HELD: no rider is disturbed.
           │                Released automatically at opening time
           │                (admin can "dispatch now" any held order)
           ▼                             │
            Dispatch engine picks a rider (nearest / round robin / manual)
                     │
                     ▼
     Rider phone rings: "New order" offer with countdown (e.g. 60 s)
        │ Accept                │ Reject / timeout
        ▼                       ▼
   Rider ASSIGNED          Offer goes to next rider
        │                  (after N tries or no rider → admin + outlet alerted,
        │                   order waits in "unassigned" queue for manual assign)
        ▼
 Rider: "Going to store" → "Arrived at store"
 Outlet: Accept → Ready for pickup (unchanged web flow)
        ▼
 Rider: "Picked up"  ──► order OUT_FOR_DELIVERY (GPS trip recording starts)
        ▼
 Rider: Navigate → "Delivered" (enter customer's 4-digit code if the setting is on)
        │                              or "Could not deliver" (reason) → admin decides
        ▼
 Order DELIVERED, trip km saved
```

Admin can at any time: **reassign** an order to another rider (rider is notified, the old rider's app removes it), **force assign** (no accept needed), or cancel.

## 3. Auto-assignment (dispatch engine)

Admin chooses the mode in **Delivery settings**:

| Mode | How a rider is chosen |
|---|---|
| **Nearest** (default) | Online riders of the order's outlet with free capacity, ranked by distance from the rider's live GPS to the outlet (uses the outlet location if GPS is older than 10 min); tie → fewer active orders |
| **Round robin** | Online riders with free capacity, the one assigned longest ago goes first |
| **Manual** | No auto offer; admin/outlet assigns from the web |

Other admin settings:
- **Offer countdown** (seconds, admin sets it, e.g. 30 / 60 / 90; default 60). The app reads it from the server, so a change applies to the next offer with no app update
- Max active orders per rider (default 3) – lets one rider carry several orders on one trip
- Max offer attempts before alerting admin (default = number of riders × 2)
- When to dispatch: as soon as payment is confirmed **during outlet hours** (decided)

**Example: 2 riders, 10 orders, max 3 each.** 6 orders get riders (3 each, nearest/round robin decides who gets which); the other 4 wait in a FIFO queue shown to the admin. Each time a rider delivers an order and frees a slot, the next queued order is offered automatically.

Timeout is enforced twice: a Celery delayed task moves the offer on when it expires, and the accept endpoint refuses an expired offer, so a late tap can never steal an order.

## 3A. Outlet hours: night and closed-outlet orders

**Today:** the website takes orders 24 hours. The only timing is a 7:30 PM "will be delivered tomorrow morning" popup hard-coded in the cart page (browser clock). Outlets have no opening hours in the database, only Active/Inactive.

**Solution:**

1. **Outlet hours managed by admin** (per outlet, on the Outlet edit page):
   - Opening and closing time for each day of the week (e.g. Mon–Sat 7:00 AM – 7:30 PM, Sun 8:00 AM – 1:00 PM), or "closed" for a day
   - **Closed dates** (holidays) and a **"Closed now"** switch for unplanned closures (outlet can also flip it from its panel)
   - Last-dispatch cut-off: orders paid less than X minutes before closing (admin sets, e.g. 20) are held for next opening, so a rider is not sent at closing time

2. **Order paid while the outlet is open** → goes to a rider immediately (normal flow).

3. **Order paid while the outlet is closed (midnight, holiday, closed now)**
   - Payment and stock work as now; order status stays *Confirmed*, marked **"Scheduled for <next opening time>"**
   - **No rider is notified at night.** Riders' phones stay silent
   - Customer sees on checkout and on the order page: "Outlet is closed now. Your order will be delivered after 7:00 AM tomorrow"
   - Admin and outlet see it in a **Held / Scheduled** list

4. **Release at opening time** (scheduler, checks every minute)
   - At opening time + a short buffer (admin sets, e.g. 15 min, to let the outlet start), held orders are released oldest first into the dispatch engine
   - Max orders per rider still applies, so 10 overnight orders with 2 riders → 3 + 3 offered, 4 wait and are offered as riders free up
   - Offers go only to riders who are **Online**. If no rider is online at opening time, orders wait and are offered the moment a rider goes online; admin is alerted if still unassigned 30 min after opening
   - Admin can **"Dispatch now"** or **force assign** any held order (urgent cases)

5. **Riders' duty** – riders go Offline at end of shift. The app reminds a rider still Online after outlet closing ("Go offline?"). Even if a rider forgets, no offers are sent outside hours.

6. **Website popup, managed by admin** (new admin page **Store hours & notice**) – replaces the hard-coded 7:30 PM popup:
   - Admin edits the popup **title, message and button text**; the message can use `{next_open}` (e.g. "tomorrow 7:00 AM") and `{closing_time}`, filled in from the real hours
   - On/off switch; preview in the admin page
   - Shown when the outlet is closed or past the cut-off, based on the server's India time (not the customer's phone clock)
   - **Homepage:** appears on every page load/reload while closed (no "seen once" memory)
   - **Before payment:** appears every time the customer taps Pay while closed, with "Continue to pay" / "Cancel"; Razorpay opens only after "Continue"
   - Uses the outlet that serves the customer's saved location; with no location yet, uses the earliest-opening active outlet
   - Same hours drive the dispatch rule, so the message and rider behaviour always match

## 4. Mobile app features

**Login & profile**
- Login with phone number + password (admin sets/resets the password from the Delivery staff page; no SMS cost)
- Stays logged in (long-lived token, refresh on open); admin deactivating a rider logs them out
- Profile: name, outlet, vehicle, document expiry warnings

**Duty**
- Online / Offline toggle (only online riders get offers); shift start/end time recorded
- Live location sent every ~15 s while online (Android foreground service with a permanent "On duty" notification, so it keeps working with the screen off)

**New order offer**
- Full-screen alert with loud ringtone + vibration, even when the app is in the background (push notification)
- Shows outlet, customer area, distance store → customer, item count, order value, countdown ring
- Accept / Reject (reject asks a quick reason)

**My orders (active)**
- List of accepted orders with status chips; multiple orders can be carried together
- **Suggested stop order** for several orders (nearest-next route)
- Order detail: items, customer name, address + house number, landmark, customer note, call customer, call outlet, delivery code prompt

**Map & routing**
- Map with rider position, outlet and customer pins, and the road route drawn (store → customer, or rider → store before pickup)
- Planned road distance and ETA for the route
- "Navigate" button opens Google Maps turn-by-turn on the phone

**Distance driven (km)**
- GPS trail recorded from "Picked up" to "Delivered" (noise filtered), actual km saved per order
- Planned road km saved too, so admin can compare
- Today / this week / this month: deliveries count, km driven (useful for fuel allowance)

**History**
- Past deliveries with date, km, time taken

**App housekeeping (because it is not on Play Store)**
- In-app update check: app asks the backend for the latest version and offers to download the new APK
- Works on a weak network: actions retry; location points are queued and sent in batches

## 5. Admin & outlet web changes (existing Next.js site)

Admin:
- **Delivery settings**: dispatch mode, offer countdown (seconds), max orders per rider, max attempts, release buffer after opening, last-dispatch cut-off before closing
- **Outlets**: weekly opening hours, closed dates, "Closed now" switch
- **Held / Scheduled orders** list with "Dispatch now"
- **Delivery staff**: set/reset app password, enable app login, last seen, app version, online status
- **Live riders map** (new page): all riders on the map with their current orders; unassigned queue with "assign" buttons
- **Order detail**: assignment timeline (offered to X at 10:02, rejected, offered to Y, accepted…), reassign / force assign, planned vs actual km, rider's trail on a map
- **Rider report** (in Reports): per rider per day – deliveries, km driven, average delivery time, rejects/timeouts
- Alerts (existing notification bell): "No rider accepted order #…", "Rider could not deliver order #…"

Outlet:
- Order card shows the assigned rider and rider status (on the way / arrived / picked up)
- "Closed now" switch and today's hours on the outlet panel; scheduled orders shown with their release time
- Existing manual rider choice stays for when the app is not used (manual mode or rider without the app)

## 6. Backend changes (FastAPI)

New/changed tables (one Alembic migration):
- `delivery_staff` + `hashed_password`, `app_enabled`, `last_login_at`, `push_token`, `app_version`, `last_assigned_at`, `last_seen_at`
- `delivery_settings` + `dispatch_mode`, `offer_timeout_seconds`, `max_active_orders_per_rider`, `max_offer_attempts`, `release_buffer_minutes`, `last_dispatch_cutoff_minutes`
- `outlets` + `closed_now`
- new `outlet_hours` (outlet, weekday, opens_at, closes_at, is_closed) and `outlet_closed_dates` (outlet, date, note)
- `orders` + `dispatch_status` (held / queued / offered / assigned), `scheduled_dispatch_at`, `rider_accepted_at`, `arrived_store_at`, `route_distance_km`, `actual_distance_km`, `delivery_failed_reason`
- new `delivery_offers` (order, rider, status offered/accepted/rejected/expired/cancelled, offered_at, expires_at, responded_at, reason)
- new `rider_location_points` (rider, order or null, lat, lng, accuracy, speed, recorded_at) – old points auto-deleted after 30 days
- new `rider_shifts` (rider, started_at, ended_at)

New API `/api/v1/rider/*` (rider token type `rider`, separate from user/outlet tokens):
login, me, duty on/off, location batch, current offer, accept, reject, active orders, order detail, arrived-at-store, picked-up, delivered, could-not-deliver, history, stats, push token, app version check.

New admin API: dispatch settings, assign / force assign / reassign, unassigned queue, live riders, offer log per order, rider km report, set rider password.

Services:
- `outlet_hours_service.py` – is the outlet open now (India time), next opening time; used by checkout, the website popup and dispatch
- `dispatch_service.py` – choose rider, create offer, expire offer, queue, hold outside hours, release at opening, re-dispatch when a slot frees or a rider goes online
- `routing_service.py` – road route + distance from our own OSRM server (`osrm` + `osrm-map` services in docker-compose, Kerala OpenStreetMap data, see `osrm/*.sh`); falls back to straight-line distance × 1.3 if it is down
- Push: Firebase Cloud Messaging (free) through Expo push service
- Rider-only WebSocket `/ws/rider` (authenticated) for instant updates while the app is open. `/ws/orders` now needs an admin or outlet login (sent as the first message) and outlets only get their own orders; customer order pages use `/ws/order/{order_number}`, which only carries that order's status. All live messages go through Redis pub/sub (`live_bus.py`), so they work with several uvicorn workers; daily scheduler jobs run in one worker only.

All existing outlet/admin status rules stay; the rider endpoints reuse `order_workflow.change_status` so stock, refunds and OTP rules are not duplicated.

## 7. Technology for the app

- **React Native with Expo (TypeScript)** – same language as the website, one Android APK, no Play Store needed
- Map: Leaflet/OpenStreetMap inside the app (same as the website, no Google Maps key or billing); turn-by-turn via the Google Maps app
- Background location: `expo-location` + `expo-task-manager` (foreground service)
- Notifications: `expo-notifications` + Firebase (needs a free Firebase project → one `google-services.json` file)
- APK build: EAS Build (free Expo account) or a local Gradle build; APK hosted on the backend for download and in-app updates
- Android only (iPhone would need an Apple developer account; can be added later)

Folder: `D:\projects\freshandsafe\delivery_app` (its own project, git added by you later).

## 8. Work order

1. Backend: migration, rider auth, dispatch engine + timeouts, rider APIs, routing, push, WebSocket
2. Admin & outlet web updates
3. Mobile app: login → duty/location → offers → orders/map/routing → km/history → update check
4. Test end to end locally (Docker backend + Android emulator/phone): 2 riders, 10 orders, nearest and round robin, timeout, reject, reassign, delivered with code, km figures
5. Build the APK and write a short setup guide (install, permissions, server URL)

## 9. Things I need from you

Decided: offer countdown set by admin; orders go to riders on payment, but only during outlet hours (held otherwise, released at opening).

1. Approve this plan (or tell me what to change/remove)
2. Confirm: React Native/Expo, Android only
3. Login with phone + password set by admin (vs SMS OTP)
4. Default outlet hours to pre-fill for all outlets (my guess from the website popup: 7:00 AM – 7:30 PM every day; you can edit per outlet afterwards)
5. Later, for push notifications and the APK build: a Firebase project and a free Expo account (I'll give exact steps; not needed to start coding)
