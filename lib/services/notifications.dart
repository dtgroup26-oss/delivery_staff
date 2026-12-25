import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models.dart';
import '../theme.dart';
import 'api.dart';
import 'events.dart';
import 'storage.dart';

/// Android fixes a channel's sound when it is created, so every built-in tone has its own channel.
/// The IDs match the backend's offer_channel().
const _offerChannels = {
  'classic': ('offers', 'New order offers', 'offer_alert'),
  'bell': ('offers_bell', 'New order offers (bell tone)', 'tone_bell'),
  'siren': ('offers_siren', 'New order offers (siren tone)', 'tone_siren'),
  'beep': ('offers_beep', 'New order offers (beep tone)', 'tone_beep'),
  'chime': ('offers_chime', 'New order offers (chime tone)', 'tone_chime'),
};
const _ordersChannel = ('orders', 'Order updates');
const _offerNotificationId = 1;

final _offerVibration = Int64List.fromList([0, 800, 400, 800, 400, 800]);
final _orderVibration = Int64List.fromList([0, 300, 200, 300]);
final _plugin = FlutterLocalNotificationsPlugin();
bool _firebaseReady = false;
int _nextId = 100;

/// Prepares notifications. Also used by the location service, which has no screen.
Future<void> initLocalNotifications({void Function(Json event)? onTap}) async {
  await _plugin.initialize(
    settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notification')),
    onDidReceiveNotificationResponse: (r) {
      final event = _payload(r.payload);
      if (event != null) onTap?.call(event);
    },
  );
}

Json? _payload(String? payload) {
  if (payload == null) return null;
  try {
    final event = jsonDecode(payload);
    return event is Json ? event : null;
  } catch (_) {
    return null;
  }
}

Future<void> createChannels() async {
  final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
  if (android == null) return;
  for (final (id, name, sound) in _offerChannels.values) {
    await android.createNotificationChannel(
      AndroidNotificationChannel(
        id,
        name,
        description: 'Rings loudly when a new order is offered to you. The store picks the tone.',
        importance: Importance.max,
        bypassDnd: true,
        sound: RawResourceAndroidNotificationSound(sound),
        vibrationPattern: _offerVibration,
        audioAttributesUsage: AudioAttributesUsage.notificationRingtone,
      ),
    );
  }
  await android.createNotificationChannel(
    AndroidNotificationChannel(
      _ordersChannel.$1,
      _ordersChannel.$2,
      description: 'Order ready, reassigned, cancelled and other updates',
      importance: Importance.high,
      vibrationPattern: _orderVibration,
    ),
  );
}

/// Rings for a new offer from the background, when push is not available.
Future<void> showOfferNotification(Offer offer, String? tone) async {
  final (id, name, sound) = _offerChannels[tone] ?? _offerChannels['classic']!;
  await _plugin.show(
    id: _offerNotificationId,
    title: 'New order: tap to accept',
    body: '${offer.orderNumber} · ${offer.customerArea.isEmpty ? 'Delivery' : offer.customerArea}',
    payload: jsonEncode({'type': 'new_offer', 'offer_id': offer.offerId, 'order_id': offer.orderId}),
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        id,
        name,
        importance: Importance.max,
        priority: Priority.max,
        category: AndroidNotificationCategory.call,
        visibility: NotificationVisibility.public,
        sound: RawResourceAndroidNotificationSound(sound),
        vibrationPattern: _offerVibration,
        color: AppColors.brand,
      ),
    ),
  );
}

Future<void> _showOrderNotification(String? title, String? body, Json event) => _plugin.show(
  id: _nextId++,
  title: title,
  body: body,
  payload: jsonEncode(event),
  notificationDetails: NotificationDetails(
    android: AndroidNotificationDetails(
      _ordersChannel.$1,
      _ordersChannel.$2,
      importance: Importance.high,
      priority: Priority.high,
      visibility: NotificationVisibility.public,
      color: AppColors.brand,
    ),
  ),
);

Future<void> clearNotifications() async {
  try {
    await _plugin.cancelAll();
  } catch (_) {
    // nothing to clear
  }
}

Future<bool> askNotificationPermission() async => (await Permission.notification.request()).isGranted;

/// Starts notifications and push. [onTap] also gets the notification that opened the app.
Future<void> setupNotifications(void Function(Json event) onTap) async {
  try {
    await initLocalNotifications(onTap: onTap);
    await createChannels();
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      final event = _payload(launch?.notificationResponse?.payload);
      if (event != null) onTap(event);
    }
  } catch (e) {
    debugPrint('Notifications are not available: $e');
  }

  // Without google-services.json there is no Firebase. Orders still arrive by the live connection,
  // the 10 s check and the location service.
  try {
    await Firebase.initializeApp();
    _firebaseReady = true;
  } catch (e) {
    debugPrint('Push is not set up: $e');
    return;
  }
  void tapped(RemoteMessage m) {
    final event = eventFromData(m.data);
    if (event != null) onTap(event);
  }

  FirebaseMessaging.onMessageOpenedApp.listen(tapped);
  FirebaseMessaging.onMessage.listen((m) {
    final event = eventFromData(m.data);
    if (event == null) return;
    emitEvent(event);
    // the offer screen rings by itself, so only the other updates show a notification
    if (event['type'] != 'new_offer' && m.notification != null) {
      unawaited(_showOrderNotification(m.notification!.title, m.notification!.body, event));
    }
  });
  // The backend sends to the classic FCM token, not to the newer installation ID.
  // ignore: deprecated_member_use
  FirebaseMessaging.instance.onTokenRefresh.listen((token) async {
    if (await Storage.token() != null) await _sendToken(token);
  });
  final first = await FirebaseMessaging.instance.getInitialMessage();
  if (first != null) tapped(first);
}

/// Gives the backend this phone's push address. Called after login.
Future<void> registerPush() async {
  try {
    final allowed = await askNotificationPermission();
    // ignore: deprecated_member_use
    final token = _firebaseReady && allowed ? await FirebaseMessaging.instance.getToken() : null;
    if (token == null) {
      await Storage.setPushRegistered(false);
    } else {
      await _sendToken(token);
    }
  } catch (e) {
    debugPrint('Push registration failed: $e');
    await Storage.setPushRegistered(false);
  }
}

Future<void> _sendToken(String token) async {
  try {
    // false when the server has no Firebase key: then the location service keeps looking for offers
    await Storage.setPushRegistered(await api.setPushToken(token));
  } catch (_) {
    await Storage.setPushRegistered(false);
  }
}
