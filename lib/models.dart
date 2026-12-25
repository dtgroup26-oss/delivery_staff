/// Data from the backend. Field names follow API.md.
library;

typedef Json = Map<String, dynamic>;

double? asDouble(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
int? asInt(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);
String asString(Object? v) => v?.toString() ?? '';
String? asText(Object? v) {
  final s = v?.toString().trim() ?? '';
  return s.isEmpty ? null : s;
}

List<T> _list<T>(Object? v, T Function(Json) f) => v is List ? v.whereType<Json>().map(f).toList() : <T>[];
Json _map(Object? v) => v is Json ? v : const {};

/// A store or customer: only the fields that place has are filled.
class Place {
  Place.fromJson(Json j)
    : name = asString(j['name']),
      phone = asString(j['phone']),
      address = asString(j['address']),
      house = asString(j['house']),
      line1 = asString(j['line1']),
      line2 = asString(j['line2']),
      city = asString(j['city']),
      zipcode = asString(j['zipcode']),
      lat = asDouble(j['lat']),
      lng = asDouble(j['lng']);

  final String name, phone, address, house, line1, line2, city, zipcode;
  final double? lat, lng;

  bool get hasPosition => lat != null && lng != null;
}

class Outlet {
  Outlet.fromJson(Json j)
    : name = asString(j['name']),
      isOpen = j['is_open'] == true,
      closesAt = DateTime.tryParse(asString(j['closes_at']));

  final String name;
  final bool isOpen;
  final DateTime? closesAt;
}

class RiderDocument {
  RiderDocument.fromJson(Json j)
    : document = asString(j['document']),
      expiry = asString(j['expiry']),
      daysLeft = asInt(j['days_left']) ?? 0,
      expired = j['expired'] == true;

  final String document, expiry;
  final int daysLeft;
  final bool expired;

  bool get needsAttention => expired || daysLeft <= 15;
}

class Profile {
  Profile.fromJson(Json j)
    : id = asInt(j['id']) ?? 0,
      name = asString(j['name']),
      phone = asString(j['phone']),
      vehicleType = asText(j['vehicle_type']),
      vehicleNumber = asText(j['vehicle_number']),
      isOnline = j['is_online'] == true,
      outlet = j['outlet'] is Json ? Outlet.fromJson(j['outlet'] as Json) : null,
      documents = _list(j['documents'], RiderDocument.fromJson),
      locationInterval = asInt(_map(j['settings'])['location_interval_seconds']) ?? 15,
      offerTone = asText(_map(j['settings'])['offer_tone']),
      offerToneUrl = asText(_map(j['settings'])['offer_tone_url']),
      latestVersion = asText(_map(j['app'])['latest_version']),
      minVersion = asText(_map(j['app'])['min_version']),
      apkUrl = asText(_map(j['app'])['apk_url']);

  final int id;
  final String name, phone;
  final String? vehicleType, vehicleNumber;
  final bool isOnline;
  final Outlet? outlet;
  final List<RiderDocument> documents;
  final int locationInterval;

  /// Built-in ring chosen by the admin: classic, bell, siren, beep or chime.
  final String? offerTone;

  /// Uploaded ring: a path on the server.
  final String? offerToneUrl;
  final String? latestVersion, minVersion, apkUrl;
}

class Offer {
  Offer.fromJson(Json j)
    : offerId = asInt(j['offer_id']) ?? 0,
      orderId = asInt(j['order_id']) ?? 0,
      orderNumber = asString(j['order_number']),
      expiresAt = DateTime.tryParse(asString(j['expires_at'])),
      secondsLeft = asDouble(j['seconds_left']),
      timeoutSeconds = asInt(j['timeout_seconds']) ?? 0,
      outlet = Place.fromJson(_map(j['outlet'])),
      customerArea = asString(j['customer_area']),
      deliveryKm = asDouble(j['delivery_distance_km']),
      riderToOutletKm = asDouble(j['rider_to_outlet_km']),
      itemCount = asInt(j['item_count']) ?? 0;

  final int offerId, orderId;
  final String orderNumber;
  final DateTime? expiresAt;
  final double? secondsLeft;
  final int timeoutSeconds;
  final Place outlet;
  final String customerArea;
  final double? deliveryKm, riderToOutletKm;
  final int itemCount;

  /// When the offer ends on this phone's clock. The clock may be wrong, so seconds_left is trusted
  /// unless expires_at is earlier but still ahead (for example a push that arrived late).
  DateTime deadline(DateTime now) {
    final bySeconds = secondsLeft == null
        ? null
        : now.add(Duration(milliseconds: (secondsLeft! * 1000).round()));
    final byTime = expiresAt;
    if (byTime == null) {
      return bySeconds ?? now.add(Duration(seconds: timeoutSeconds > 0 ? timeoutSeconds : 60));
    }
    if (bySeconds == null) return byTime;
    return byTime.isAfter(now) && byTime.isBefore(bySeconds) ? byTime : bySeconds;
  }
}

class OrderItem {
  OrderItem.fromJson(Json j) : name = asString(j['name']), quantity = asString(j['quantity']);
  final String name, quantity;
}

class Order {
  Order.fromJson(Json j)
    : id = asInt(j['id']) ?? 0,
      orderNumber = asString(j['order_number']),
      status = asString(j['status']),
      outletReady = j['outlet_ready'] == true,
      canPickUp = j['can_pick_up'] == true,
      pickedUpFlag = j['picked_up'] == true,
      arrivedAtStore = j['arrived_at_store'] == true,
      failedReason = asText(j['failed_reason']),
      outlet = Place.fromJson(_map(j['outlet'])),
      customer = Place.fromJson(_map(j['customer'])),
      totalAmount = asDouble(j['total_amount']),
      payment = asString(j['payment']),
      itemCount = asInt(j['item_count']) ?? 0,
      deliveryKm = asDouble(j['delivery_distance_km']),
      routeKm = asDouble(j['route_distance_km']),
      actualKm = asDouble(j['actual_distance_km']),
      acceptedAt = asText(j['accepted_at']),
      pickedUpAt = asText(j['picked_up_at']),
      deliveredAt = asText(j['delivered_at']),
      cancelledAt = asText(j['cancelled_at']),
      items = _list(j['items'], OrderItem.fromJson),
      customerNote = asText(j['customer_note']),
      requiresOtp = j['requires_otp'] == true,
      navigateUrl = asText(j['navigate_url']),
      minutesTaken = asDouble(j['minutes_taken']);

  final int id;
  final String orderNumber, status, payment;
  final bool outletReady, canPickUp, pickedUpFlag, arrivedAtStore, requiresOtp;
  final String? failedReason, customerNote, navigateUrl;
  final Place outlet, customer;
  final double? totalAmount, deliveryKm, routeKm, actualKm, minutesTaken;
  final int itemCount;

  /// Ready-made text from the server, e.g. "13 Dec 2026, 10:02 AM".
  final String? acceptedAt, pickedUpAt, deliveredAt, cancelledAt;
  final List<OrderItem> items;

  bool get finished => status == 'delivered' || status == 'cancelled';
  bool get pickedUp => pickedUpFlag || status == 'out_for_delivery';
}

typedef Point = ({double lat, double lng});

List<Point> parseGeometry(Object? v) {
  if (v is! List) return const [];
  final out = <Point>[];
  for (final p in v) {
    if (p is List && p.length >= 2) {
      final lat = asDouble(p[0]), lng = asDouble(p[1]);
      if (lat != null && lng != null) out.add((lat: lat, lng: lng));
    }
  }
  return out;
}

class RouteInfo {
  RouteInfo.fromJson(Json j)
    : leg = asString(j['leg']),
      distanceKm = asDouble(j['distance_km']),
      durationMin = asDouble(j['duration_min']),
      geometry = parseGeometry(j['geometry']),
      approximate = j['approximate'] == true,
      navigateUrl = asText(j['navigate_url']);

  final String leg;
  final double? distanceKm, durationMin;
  final List<Point> geometry;
  final bool approximate;
  final String? navigateUrl;
}

/// API.md does not define the stop fields, so the likely names are all read.
class RouteStop {
  RouteStop.fromJson(Json j)
    : isOutlet = RegExp('outlet|store|pickup').hasMatch(asString(j['type'] ?? j['kind']).toLowerCase()),
      orderId = asInt(j['order_id']),
      orderNumber = asText(j['order_number']),
      name = asText(j['label']) ?? asText(j['name']) ?? asText(j['customer_name']),
      address = asText(j['address']),
      lat = asDouble(j['lat']),
      lng = asDouble(j['lng']);

  final bool isOutlet;
  final int? orderId;
  final String? orderNumber, name, address;
  final double? lat, lng;

  String get title => [
    isOutlet ? 'Pick up' : 'Deliver',
    if (orderNumber != null) ' #$orderNumber',
    if (name != null) ' – $name',
  ].join();
}

class RoutePlan {
  RoutePlan.fromJson(Json j)
    : stops = _list(j['stops'], RouteStop.fromJson),
      distanceKm = asDouble(j['distance_km']),
      durationMin = asDouble(j['duration_min']),
      geometry = parseGeometry(j['geometry']),
      navigateUrl = asText(j['navigate_url']),
      approximate = j['approximate'] == true;

  final List<RouteStop> stops;
  final double? distanceKm, durationMin;
  final List<Point> geometry;
  final String? navigateUrl;
  final bool approximate;
}

class HistoryPage {
  HistoryPage.fromJson(Json j)
    : orders = _list(j['orders'], Order.fromJson),
      total = asInt(j['total']) ?? 0,
      page = asInt(j['page']) ?? 1,
      pages = asInt(j['pages']) ?? 1;

  final List<Order> orders;
  final int total, page, pages;
}

class StatsPeriod {
  StatsPeriod.fromJson(Json j)
    : deliveries = asInt(j['deliveries']) ?? 0,
      deliveryKm = asDouble(j['delivery_km']),
      totalKm = asDouble(j['total_km']),
      avgMinutes = asDouble(j['avg_minutes']),
      rejected = asInt(j['rejected']) ?? 0;

  final int deliveries, rejected;
  final double? deliveryKm, totalKm, avgMinutes;
}

class Stats {
  Stats.fromJson(Json j)
    : today = StatsPeriod.fromJson(_map(j['today'])),
      week = StatsPeriod.fromJson(_map(j['week'])),
      month = StatsPeriod.fromJson(_map(j['month']));

  final StatsPeriod today, week, month;
}
