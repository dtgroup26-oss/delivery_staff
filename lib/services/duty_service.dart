import 'dart:async';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:geolocator/geolocator.dart';

import '../models.dart';
import 'api.dart';
import 'location_queue.dart';
import 'notifications.dart';
import 'storage.dart';
import 'version.dart';

/// Sent from the service to the app when the server ended the session.
const dutyLoggedOut = 'logged_out';

/// Sent from the service to the app when the server put the rider off duty.
const dutyWentOffline = 'went_offline';

@pragma('vm:entry-point')
void dutyServiceMain() {
  DartPluginRegistrant.ensureInitialized();
  FlutterForegroundTask.setTaskHandler(_DutyTask());
}

/// Runs in its own isolate inside an Android foreground service, so it keeps working with the screen off
/// and after the app is swiped away. Sends the rider's position and, without push, rings for new offers.
class _DutyTask extends TaskHandler {
  StreamSubscription<Position>? _positions;
  Duration _interval = const Duration(seconds: 15);
  Future<void> _work = Future.value();
  bool _offerCheckRunning = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    await loadAppVersion();
    try {
      await initLocalNotifications();
    } catch (e) {
      debugPrint('Service notifications are not available: $e');
    }
    final seconds = await FlutterForegroundTask.getData<int>(key: 'interval');
    if (seconds != null) _interval = Duration(seconds: seconds);
    _listen();
  }

  void _listen() {
    _positions ??=
        Geolocator.getPositionStream(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.high,
            distanceFilter: 0,
            intervalDuration: _interval,
          ),
        ).listen(
          (p) => _enqueue(() async {
            await LocationQueue.add(pointFrom(p));
            await _flush();
          }),
          onError: (Object _) => _dropStream(), // location switched off: tried again on the next tick
          onDone: _dropStream,
        );
  }

  void _dropStream() {
    unawaited(_positions?.cancel());
    _positions = null;
  }

  /// One job at a time, so points are never sent twice.
  void _enqueue(Future<void> Function() job) {
    _work = _work.then((_) => job()).catchError((Object e) => debugPrint('Location job failed: $e'));
  }

  Future<void> _flush() async {
    String? message;
    final result = await LocationQueue.flush(onLoggedOut: (m) => message = m);
    if (result == FlushResult.loggedOut) {
      await LocationQueue.clear();
      await Storage.setToken(null);
      await Storage.setLogoutMessage(message ?? 'Your session has ended. Please log in again.');
      FlutterForegroundTask.sendDataToMain(dutyLoggedOut);
      await FlutterForegroundTask.stopService();
    } else if (result == FlushResult.offline) {
      FlutterForegroundTask.sendDataToMain(dutyWentOffline);
      await FlutterForegroundTask.stopService();
    }
  }

  @override
  void onRepeatEvent(DateTime timestamp) {
    _listen();
    unawaited(_checkOffer());
  }

  Future<void> _checkOffer() async {
    if (_offerCheckRunning) return;
    _offerCheckRunning = true;
    try {
      if (await FlutterForegroundTask.isAppOnForeground) return; // the offer screen handles it
      if (await Storage.pushRegistered()) return; // the server's push rings
      final offer = await api.currentOffer();
      if (offer == null || await Storage.notifiedOffer() == offer.offerId) return;
      await showOfferNotification(offer, await Storage.offerTone());
      await Storage.setNotifiedOffer(offer.offerId); // only once shown, so a failure is tried again
    } catch (e) {
      debugPrint('Background offer check failed: $e');
    } finally {
      _offerCheckRunning = false;
    }
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async => _dropStream();

  @override
  void onNotificationPressed() => FlutterForegroundTask.launchApp();
}

Json pointFrom(Position p) => {
  'lat': p.latitude,
  'lng': p.longitude,
  'accuracy': p.accuracy,
  'speed': p.speed >= 0 ? p.speed : null,
  'recorded_at': p.timestamp.toUtc().toIso8601String(),
};

/// The app's side of the service.
abstract final class DutyService {
  static int? _runningInterval;

  static Future<bool> get isRunning async {
    try {
      return await FlutterForegroundTask.isRunningService;
    } catch (_) {
      return false;
    }
  }

  static Future<void> start(int intervalSeconds) async {
    final seconds = intervalSeconds < 5 ? 5 : intervalSeconds;
    if (await isRunning) {
      if (_runningInterval == seconds) return;
      await FlutterForegroundTask.stopService();
    }
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'on_duty',
        channelName: 'On duty',
        channelDescription: 'Shown while your location is shared with the store.',
        channelImportance: NotificationChannelImportance.LOW,
        priority: NotificationPriority.LOW,
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(seconds * 1000),
        stopWithTask: false,
      ),
    );
    await FlutterForegroundTask.saveData(key: 'interval', value: seconds);
    final result = await FlutterForegroundTask.startService(
      serviceId: 7001,
      serviceTypes: [ForegroundServiceTypes.location],
      notificationTitle: 'On duty – sharing location',
      notificationText: 'Fresh & Safe can send you orders. Go offline in the app to stop.',
      notificationIcon: const NotificationIcon(metaDataName: 'com.freshandsafe.rider.DUTY_ICON'),
      callback: dutyServiceMain,
    );
    if (result is ServiceRequestFailure) {
      debugPrint('Could not start location sharing: ${result.error}');
    } else {
      _runningInterval = seconds;
    }
  }

  static Future<void> stop() async {
    _runningInterval = null;
    try {
      // the limit makes sure that logging out always finishes
      await () async {
        if (await isRunning) await FlutterForegroundTask.stopService();
      }().timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('Could not stop location sharing: $e');
    }
  }

  /// Stops the service and sends what is left. The service goes first: only one side may send.
  static Future<void> stopAndFlush() async {
    await stop();
    try {
      await LocationQueue.flush();
    } catch (_) {
      // points stay on the phone
    }
  }
}
