import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:freshandsafe_rider/main.dart';
import 'package:freshandsafe_rider/models.dart';
import 'package:freshandsafe_rider/services/api.dart';
import 'package:freshandsafe_rider/services/events.dart';
import 'package:freshandsafe_rider/services/location_queue.dart';
import 'package:freshandsafe_rider/services/storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// A pretend backend: runs the whole app through its screens without a phone or a server.
class FakeServer {
  final calls = <String>[];
  final bodies = <String, Json>{};
  bool online = false;
  Json? offer;
  Json order = {};
  int? failWith;
  bool accepted = false;
  Json app = {};

  Json get profile => {
    'id': 1,
    'name': 'Test Rider',
    'phone': '9000000000',
    'vehicle_type': 'Bike',
    'vehicle_number': 'KL-07',
    'is_online': online,
    'outlet': {'id': 1, 'name': 'Kochi Store', 'is_open': true, 'closes_at': null},
    'documents': [
      {'document': 'Driving licence', 'expiry': '01 Jan 2027', 'days_left': 5, 'expired': false},
    ],
    'settings': {'location_interval_seconds': 15, 'offer_tone': 'bell'},
    'app': app,
  };

  Future<http.Response> handle(http.Request r) async {
    final path = r.url.path.replaceFirst('/api/v1/rider', '');
    calls.add('${r.method} $path');
    if (r.body.isNotEmpty) bodies[path] = jsonDecode(r.body) as Json;
    if (failWith != null) {
      return _json({'detail': 'Your account is switched off.'}, failWith!);
    }
    Object? answer = {};
    switch (path) {
      case '/auth/login':
        if (bodies[path]!['password'] != 'right') {
          return _json({'detail': 'Wrong phone number or password.'}, 400);
        }
        answer = {'access_token': 'T', 'rider': profile};
      case '/me':
        answer = profile;
      case '/duty':
        online = bodies[path]!['online'] as bool;
        answer = profile;
      case '/stats':
        final p = {'deliveries': 3, 'delivery_km': 12.5, 'total_km': 30, 'avg_minutes': 25, 'rejected': 1};
        answer = {'today': p, 'week': p, 'month': p};
      case '/offers/current':
        answer = {'offer': offer};
      case '/orders/active':
        answer = accepted ? [order] : [];
      case '/offers/7/accept':
        accepted = true;
        offer = null;
        answer = order;
      case '/offers/7/reject':
        offer = null;
      case '/orders/5':
        answer = order;
      case '/orders/5/arrived':
        order = {...order, 'arrived_at_store': true};
        answer = order;
      case '/orders/5/delivered':
        if (bodies[path]!['otp'] != '1234') return _json({'detail': 'Wrong delivery code.'}, 400);
        accepted = false;
        order = {...order, 'status': 'delivered'};
        answer = order;
      case '/orders/5/route':
        answer = {
          'leg': 'to_outlet',
          'distance_km': 2.0,
          'duration_min': 8,
          'geometry': [],
          'approximate': true,
        };
      case '/orders/history':
        answer = {
          'orders': [order],
          'total': 1,
          'page': 1,
          'pages': 1,
        };
      case '/location':
        answer = {'is_online': online};
    }
    return _json(answer, 200);
  }

  http.Response _json(Object? body, int status) => http.Response.bytes(utf8.encode(jsonEncode(body)), status);
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late FakeServer server;
  late bool serviceRunning;

  setUp(() {
    server = FakeServer()
      ..order = {
        'id': 5,
        'order_number': 'FS-5',
        'status': 'preparing',
        'can_pick_up': false,
        'requires_otp': true,
        'total_amount': 450,
        'payment': 'Paid online',
        'item_count': 1,
        'outlet': {'name': 'Kochi Store', 'phone': '1'},
        'customer': {'name': 'Asha', 'line1': 'MG Road', 'city': 'Kochi', 'phone': '2'},
        'items': [
          {'name': 'Pomfret', 'quantity': '1 kg'},
        ],
      };
    api.client = MockClient(server.handle);
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    SharedPreferences.setMockInitialValues({}); // used by flutter_foreground_task
    FlutterForegroundTask.resetStatic();
    serviceRunning = false;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_foreground_task/methods'),
      (call) async {
        if (call.method == 'startService') serviceRunning = true;
        if (call.method == 'stopService') serviceRunning = false;
        return call.method == 'isRunningService' ? serviceRunning : null;
      },
    );
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/geolocator'),
      (call) async => call.method == 'isLocationServiceEnabled' ? true : null,
    );
    // permission_handler: every permission is granted (1)
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async =>
          call.method == 'requestPermissions' ? {for (final p in call.arguments as List) p as int: 1} : 1,
    );
  });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  void phoneScreen(WidgetTester t) {
    t.view.physicalSize = const Size(1080, 2340);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
  }

  Future<void> start(WidgetTester t, {bool signedIn = true}) async {
    phoneScreen(t);
    if (signedIn) await Storage.setToken('T');
    await t.pumpWidget(const RiderApp());
    await settle(t);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  }

  Future<void> tap(WidgetTester t, String text) async {
    await t.ensureVisible(find.text(text).last);
    await t.pump();
    await t.tap(find.text(text).last);
    await settle(t);
  }

  Json newOffer() => {
    'type': 'new_offer',
    'offer_id': 7,
    'order_id': 5,
    'order_number': 'FS-5',
    'seconds_left': 60,
    'timeout_seconds': 60,
    'outlet': {'name': 'Kochi Store', 'address': 'Market Road'},
    'customer_area': 'MG Road',
    'delivery_distance_km': 3.2,
    'rider_to_outlet_km': 1.1,
    'item_count': 2,
  };

  testWidgets('login shows the server message, then opens home', (t) async {
    await start(t, signedIn: false);
    await tap(t, 'Log in');
    expect(find.text('Enter your phone number and password.'), findsOneWidget);
    await t.enterText(find.byKey(const Key('phone')), '9000000000');
    await t.enterText(find.byKey(const Key('password')), 'wrong');
    await tap(t, 'Log in');
    expect(find.text('Wrong phone number or password.'), findsOneWidget);
    await t.enterText(find.byKey(const Key('password')), 'right');
    await tap(t, 'Log in');
    expect(find.text('OFFLINE'), findsOneWidget);
    expect(find.text('Driving licence expires in 5 days (01 Jan 2027).'), findsOneWidget);
    expect(await Storage.token(), 'T');
    await close(t);
  });

  testWidgets('accept an offer, arrive and deliver with the code', (t) async {
    await start(t);
    emitEvent(newOffer());
    await settle(t);
    expect(find.text('New order'), findsOneWidget);
    expect(find.text('You → store: 1.1 km'), findsOneWidget);
    expect(find.textContaining('₹'), findsNothing); // the order value stays hidden
    await tap(t, 'Accept');
    expect(server.calls, contains('POST /offers/7/accept'));
    expect(find.text('Store is still getting the order ready'), findsNothing);
    expect(find.text('Arrived at store'), findsOneWidget);
    expect(find.text('Approximate (straight line)'), findsOneWidget);
    await tap(t, 'Arrived at store');
    expect(find.text('✓ You are at the store'), findsOneWidget);

    server.order = {...server.order, 'status': 'out_for_delivery', 'picked_up': true};
    emitEvent({'type': 'order_updated', 'order_id': 5});
    await settle(t);
    await tap(t, 'Delivered');
    await t.enterText(find.byKey(const Key('otp')), '9999');
    await t.pump();
    await tap(t, 'Confirm');
    expect(find.text('Wrong delivery code.'), findsWidgets);
    await t.enterText(find.byKey(const Key('otp')), '1234');
    await t.pump();
    await tap(t, 'Confirm');
    expect(find.text('Order #FS-5 delivered.'), findsOneWidget);
    expect(find.text('Active orders (0)'), findsOneWidget);
    await close(t);
  });

  testWidgets('reject needs a reason and the offer does not come back', (t) async {
    await start(t);
    emitEvent(newOffer());
    await settle(t);
    await t.binding.handlePopRoute(); // Back asks for a reason
    await settle(t);
    expect(find.text('Why are you rejecting?'), findsOneWidget);
    await tap(t, 'Too far');
    await tap(t, 'Reject order');
    expect(server.bodies['/offers/7/reject'], {'reason': 'Too far'});
    expect(find.text('New order'), findsNothing);
    emitEvent(newOffer());
    await settle(t);
    expect(find.text('New order'), findsNothing);
    await close(t);
  });

  testWidgets('going online and offline starts and stops location sharing', (t) async {
    await start(t);
    await tap(t, 'OFFLINE');
    expect(find.text('Allow location all the time'), findsNothing); // already allowed
    expect(find.text('ONLINE'), findsOneWidget);
    await settle(t);
    expect(serviceRunning, true);
    await tap(t, 'ONLINE');
    expect(find.text('OFFLINE'), findsOneWidget);
    await settle(t);
    expect(serviceRunning, false);
    await close(t);
  });

  testWidgets('without the location permission the rider is taken off duty', (t) async {
    server.online = true;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter.baseflow.com/permissions/methods'),
      (call) async => 0,
    );
    await start(t);
    expect(server.bodies['/duty'], {'online': false});
    expect(find.text('OFFLINE'), findsOneWidget);
    expect(serviceRunning, false);
    await close(t);
  });

  for (final size in const [Size(320, 568), Size(360, 640), Size(412, 915)]) {
    testWidgets('Accept and Reject are visible without scrolling on ${size.width}x${size.height}', (t) async {
      await start(t);
      t.view.physicalSize = size * 3;
      emitEvent(newOffer());
      await settle(t);
      for (final text in ['Accept', 'Reject']) {
        expect(t.getRect(find.text(text)).bottom, lessThan(size.height));
        expect(find.text(text).hitTestable(), findsOneWidget);
      }
      await close(t);
    });
  }

  testWidgets('withdrawn offer closes', (t) async {
    await start(t);
    emitEvent(newOffer());
    await settle(t);
    emitEvent({'type': 'offer_cancelled', 'offer_id': 7});
    await settle(t);
    expect(find.text('New order'), findsNothing);
    expect(find.text('The offer was withdrawn.'), findsOneWidget);
    await close(t);
  });

  testWidgets('cancelled order closes its screen and explains', (t) async {
    server.accepted = true;
    await start(t);
    await tap(t, '#FS-5');
    expect(find.text('CUSTOMER'), findsOneWidget);
    server.accepted = false;
    emitEvent({'type': 'order_cancelled', 'order_id': 5, 'message': 'Customer cancelled.'});
    await settle(t);
    expect(find.text('CUSTOMER'), findsNothing);
    expect(find.text('Order cancelled'), findsOneWidget);
    await close(t);
  });

  testWidgets('every other screen opens', (t) async {
    await start(t);
    for (final (button, text) in [
      ('History', '1 orders'),
      ('Stats', 'This month'),
      ('Profile', 'PHONE SETTINGS'),
    ]) {
      await tap(t, button);
      expect(find.text(text), findsOneWidget, reason: button);
      await t.pageBack();
      await settle(t);
    }
    await close(t);
  });

  testWidgets('switched-off rider is logged out with the reason', (t) async {
    server.online = true;
    await start(t);
    expect(serviceRunning, true);
    server.failWith = 401;
    emitEvent(ordersChanged);
    await settle(t);
    expect(find.text('Your account is switched off.'), findsOneWidget);
    expect(await Storage.token(), null);
    expect(serviceRunning, false);
    await close(t);
  });

  testWidgets('too old version is blocked', (t) async {
    server.app = {
      'min_version': '99.0.0',
      'latest_version': '99.0.0',
      'apk_url': 'http://not-secure/app.apk',
    };
    await start(t);
    expect(find.text('Update required'), findsOneWidget);
    expect(find.text('Ask your admin for the new app file.'), findsOneWidget); // http links are not offered
    await close(t);
  });

  test('location points are kept offline and sent later in batches', () async {
    await Storage.setToken('T');
    server.online = true;
    for (var i = 0; i < 3; i++) {
      await LocationQueue.add({'lat': i});
    }
    final working = api.client;
    api.client = MockClient((_) async => throw http.ClientException('no internet'));
    expect(await LocationQueue.flush(), FlushResult.retryLater);
    expect(await LocationQueue.count(), 3);
    api.client = working;
    expect(await LocationQueue.flush(), FlushResult.done);
    expect(await LocationQueue.count(), 0);
    expect((server.bodies['/location']!['points'] as List).length, 3);

    await LocationQueue.add({'lat': 1});
    server.failWith = 422; // refused points must not block the queue
    expect(await LocationQueue.flush(), FlushResult.done);
    await LocationQueue.add({'lat': 1});
    server.failWith = 401;
    expect(await LocationQueue.flush(), FlushResult.loggedOut);
    server.failWith = null;
    server.online = false;
    expect(await LocationQueue.flush(), FlushResult.offline);
  });
}
