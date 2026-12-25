import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';
import 'api.dart';

enum FlushResult { done, retryLater, offline, loggedOut }

/// GPS points waiting to be sent. Points that cannot be sent stay on the phone and go with the next batch.
///
/// Only one side may use [flush] at a time: the location service while it runs, otherwise the app.
abstract final class LocationQueue {
  static const _key = 'rider_location_queue';
  static const maxBatch = 500; // backend limit per request
  static const maxQueue = 5000; // about 20 hours at 15 s; the oldest are dropped beyond this

  static SharedPreferencesAsync get _prefs => SharedPreferencesAsync();

  static Future<List<Json>> _read() async {
    try {
      final data = jsonDecode(await _prefs.getString(_key) ?? '[]');
      return data is List ? data.whereType<Json>().toList() : [];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _write(List<Json> points) =>
      points.isEmpty ? _prefs.remove(_key) : _prefs.setString(_key, jsonEncode(points));

  static Future<int> count() async => (await _read()).length;
  static Future<void> clear() => _prefs.remove(_key);

  static Future<void> add(Json point) async {
    final queue = await _read()
      ..add(point);
    await _write(queue.length > maxQueue ? queue.sublist(queue.length - maxQueue) : queue);
  }

  /// [FlushResult.offline]: the server has the rider off duty. [onLoggedOut] gets the server's message.
  static Future<FlushResult> flush({void Function(String message)? onLoggedOut}) async {
    while (true) {
      final queue = await _read();
      if (queue.isEmpty) return FlushResult.done;
      final batch = queue.take(maxBatch).toList();
      var online = true;
      try {
        online = await api.sendLocation(batch);
      } on ApiException catch (e) {
        if (e.status == 401) {
          onLoggedOut?.call(e.message);
          return FlushResult.loggedOut;
        }
        // 400/422: the server refuses this batch. Drop it so it does not block the queue forever.
        if (e.status != 400 && e.status != 422) return FlushResult.retryLater;
      }
      await _write((await _read()).skip(batch.length).toList());
      if (!online) return FlushResult.offline;
    }
  }
}
