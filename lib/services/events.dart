import 'dart:async';
import 'dart:convert';

import '../models.dart';

/// In-app events: live messages, push notifications and local actions all go through here.
final _controller = StreamController<Json>.broadcast();

Stream<Json> get appEvents => _controller.stream;
void emitEvent(Json event) => _controller.add(event);

const ordersChanged = {'type': 'orders_changed'};

/// Events that mean the active orders must be reloaded.
bool isOrderEvent(Json e) => const {
  'order_assigned',
  'order_removed',
  'order_cancelled',
  'order_ready',
  'order_updated',
  'orders_changed',
}.contains(e['type']);

/// Reads the event out of a notification. Firebase only carries text values, so the backend sends the
/// whole event as JSON under "event".
Json? eventFromData(Json data) {
  final event = data['event'];
  if (event is String) {
    try {
      final parsed = jsonDecode(event);
      if (parsed is Json && parsed['type'] is String) return parsed;
    } catch (_) {
      return null;
    }
  }
  return data['type'] is String ? data : null;
}
