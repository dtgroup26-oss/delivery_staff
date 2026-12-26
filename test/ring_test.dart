import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freshandsafe_rider/services/notifications.dart';
import 'package:freshandsafe_rider/services/storage.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// Offers that arrive while the app is closed.
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final shown = <Map<Object?, Object?>>[];

  setUp(() async {
    shown.clear();
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    await Storage.setToken('token');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dexterous.com/flutter/local_notifications'),
      (call) async {
        if (call.method == 'show') shown.add(call.arguments as Map<Object?, Object?>);
        return call.method == 'initialize' ? true : null;
      },
    );
  });

  RemoteMessage push(Map<String, Object?> event) => RemoteMessage(data: {'event': jsonEncode(event)});
  Map<String, Object?> offer(int id, {num seconds = 60}) => {
    'type': 'new_offer',
    'offer_id': id,
    'order_id': 9,
    'order_number': 'FS-9',
    'customer_area': 'Kochi',
    'seconds_left': seconds,
  };

  test('rings without a break for the 60 seconds of the offer', () async {
    await onBackgroundPush(push(offer(7)));
    final android = shown.single['platformSpecifics']! as Map<Object?, Object?>;
    expect(android['additionalFlags'], [4]); // FLAG_INSISTENT
    expect(android['timeoutAfter'], inInclusiveRange(59000, 60000));
    expect(android['channelId'], 'offers');
    expect(shown.single['body'], 'FS-9 · Kochi');
  });

  test('the same offer starts ringing once, the next one rings again', () async {
    await onBackgroundPush(push(offer(7)));
    await onBackgroundPush(push(offer(7)));
    expect(shown.length, 1);
    await onBackgroundPush(push(offer(8)));
    expect(shown.length, 2);
  });

  test('silent for an ended offer, another update, and after logout', () async {
    await onBackgroundPush(push(offer(7, seconds: 0)));
    await onBackgroundPush(push({'type': 'order_ready'}));
    await Storage.setToken(null);
    await onBackgroundPush(push(offer(8)));
    expect(shown, isEmpty);
  });
}
