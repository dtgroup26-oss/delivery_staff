# Rider app ↔ backend API

Base URL: `{SERVER}/api/v1` (e.g. `https://api.example.com/api/v1`, local `http://10.0.2.2:8000/api/v1` from the Android emulator).
All rider endpoints except login need `Authorization: Bearer <token>`. A `401` means log out (password reset, deactivated, or token expired).
Errors come as `{"detail": "message for the rider"}` (show it as is).

## Auth
| Method | Path | Body | Returns |
|---|---|---|---|
| POST | `/rider/auth/login` | `{phone, password, app_version}` | `{access_token, token_type, rider: Profile}`. Every login starts **off duty** (and drops any offer left open on another phone): going online is what asks for location. |
| GET | `/rider/me?app_version=1.0.0` | | `Profile` |
| PUT | `/rider/push-token` | `{token}` (Firebase token, or null) | `{ok, push}` (`push: false` = the server cannot send push, so the app looks for offers itself) |
| POST | `/rider/auth/logout` | | `{ok}` (goes offline, clears push token) |

`Profile`:
```json
{ "id": 1, "name": "Ravi", "phone": "9876543210", "vehicle_type": "Bike", "vehicle_number": "KL07AB1234",
  "is_online": true, "app_enabled": true,
  "outlet": {"id": 1, "name": "Kaloor", "phone": "...", "address": "...", "lat": 10.0, "lng": 76.3, "is_open": true, "closes_at": "2026-12-13T19:30:00+05:30"},
  "documents": [{"document": "Insurance", "expiry": "2026-12-20", "days_left": 7, "expired": false}],
  "settings": {"offer_timeout_seconds": 60, "location_interval_seconds": 15, "require_delivery_otp": false, "max_active_orders": 3, "dispatch_mode": "nearest",
               "offer_tone": "classic", "offer_tone_url": null},
  // offer_tone: classic | bell | siren | beep | chime (built into the app; offer pushes use channel "offers" or "offers_<tone>")
  // offer_tone_url: admin-uploaded sound, a path on the server; played on the offer screen, falls back to offer_tone
  "app": {"latest_version": "1.0.1", "min_version": "1.0.0", "apk_url": "https://.../rider.apk"} }
```

## Admin: offer tone

- `PUT /delivery-settings/` with `offer_tone` picks the built-in tone.
- `POST /delivery-settings/offer-tone` (multipart `file`, admin) uploads a tone: MP3, WAV, OGG or M4A, max 1 MB, checked by content. Saved as `/static/uploads/tones/<random>.<ext>`; the previous upload is deleted.
- `DELETE /delivery-settings/offer-tone` removes the upload.

## Duty and location
| Method | Path | Body | Returns |
|---|---|---|---|
| PUT | `/rider/duty` | `{online: bool}` | `Profile` (403 if admin has not enabled app orders) |
| POST | `/rider/location` | `{points: [{lat, lng, accuracy, speed, recorded_at (ISO)}]}` max 500 | `{ok, saved, is_online}` |

Send location every `settings.location_interval_seconds` while online (batch when offline network, send queued points later).
The server treats a rider as reachable only if it heard from the app in the last 3 minutes.

## Offers
| Method | Path | Body | Returns |
|---|---|---|---|
| GET | `/rider/offers/current` | | `{offer: Offer or null}` |
| POST | `/rider/offers/{offer_id}/accept` | | `Order` (409 = taken/expired: show message, close offer) |
| POST | `/rider/offers/{offer_id}/reject` | `{reason}` | `{ok}`. A rider who rejects an order is never offered that order again; if every rider on duty at the store rejects it, it becomes `unassigned` and the admin is alerted. (A rider who only let an offer time out can get it again, after the others.) |

`Offer`:
```json
{ "offer_id": 5, "order_id": 12, "order_number": "FS123", "expires_at": "ISO", "seconds_left": 54, "timeout_seconds": 60,
  "outlet": {"name": "...", "address": "...", "lat": 0, "lng": 0},
  "customer_area": "Edappally, Kochi, 682024", "customer_lat": 0, "customer_lng": 0,
  "delivery_distance_km": 3.2, "rider_to_outlet_km": 1.1, "item_count": 4 }  (no order value on offers)
```

## Orders
| Method | Path | Body | Returns |
|---|---|---|---|
| GET | `/rider/orders/active` | | `Order[]` |
| GET | `/rider/orders/{id}` | | `Order` |
| GET | `/rider/orders/{id}/route` | | `Route` for the next leg |
| GET | `/rider/route-plan` | | `{stops[], distance_km, duration_min, geometry, navigate_url}` |
| POST | `/rider/orders/{id}/arrived` | | `Order` |
| POST | `/rider/orders/{id}/picked-up` | | `Order` (400 if outlet has not accepted yet) |
| POST | `/rider/orders/{id}/delivered` | `{otp}` | `Order` (400 wrong code) |
| POST | `/rider/orders/{id}/failed` | `{reason}` | `Order` (admin decides next step) |
| GET | `/rider/orders/history?page=1&limit=20` | | `{orders: Order[] (+minutes_taken), total, page, pages}` |
| GET | `/rider/stats` | | `{today, week, month}` each `{deliveries, delivery_km, total_km, avg_minutes, rejected}` |

`Order`:
```json
{ "id": 12, "order_number": "FS123", "status": "confirmed|preparing|ready_for_pickup|out_for_delivery|delivered|cancelled",
  "outlet_ready": false, "can_pick_up": true, "picked_up": false, "arrived_at_store": false, "failed_reason": null,
  "outlet": {"name": "", "phone": "", "address": "", "lat": 0, "lng": 0},
  "customer": {"name": "", "phone": "", "house": "", "line1": "", "line2": "", "city": "", "zipcode": "", "lat": 0, "lng": 0},
  "total_amount": 650, "payment": "Paid online", "item_count": 4,
  "delivery_distance_km": 3.2, "route_distance_km": 3.9, "actual_distance_km": null,
  "accepted_at": "13 Dec 2026, 10:02 AM", "picked_up_at": null, "delivered_at": null, "cancelled_at": null,
  "items": [{"name": "Seer fish", "quantity": 2}], "customer_note": "", "requires_otp": false, "navigate_url": "https://www.google.com/maps/dir/?api=1&..." }
```
`Route`: `{leg: "to_outlet|to_customer|outlet_to_customer", distance_km, duration_min, geometry: [[lat,lng],...], approximate, start, end, outlet, customer, store_to_customer_km, navigate_url}`

## Live channel
`ws(s)://{SERVER}/ws/rider`; first message `{"type":"auth","token":"<token>"}` within 10 s (server answers `{"type":"auth_ok"}`, or closes with code 4401 if the login is refused or later revoked); then send `"ping"` every 25 s. Messages (`type`):
`new_offer` (Offer fields), `offer_expired`, `offer_cancelled`, `order_assigned`, `order_removed`, `order_cancelled`, `order_ready`, `order_updated`.
The same events also arrive by push, with the event as JSON text in `data.event`. `new_offer` is a data-only message: the app shows it itself, so that it can keep ringing. The others are notifications on channel `orders`.
