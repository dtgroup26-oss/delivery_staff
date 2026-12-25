import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models.dart';
import 'storage.dart';

abstract final class Location {
  static Future<bool> get allowed => Permission.locationWhenInUse.isGranted;
  static Future<bool> get allowedAlways => Permission.locationAlways.isGranted;

  static Future<bool> ask() async => (await Permission.locationWhenInUse.request()).isGranted;

  /// Opens Android's "Allow all the time" page. Call only after explaining why.
  static Future<void> askAlways() async {
    await Storage.markBackgroundAsked();
    await Permission.locationAlways.request();
  }

  /// The phone-wide location switch.
  static Future<bool> get switchedOn async {
    try {
      return await Geolocator.isLocationServiceEnabled();
    } catch (_) {
      return true;
    }
  }

  /// Asks Android to turn the location switch on. Android's own dialog needs the app permission;
  /// without it the settings page opens and the rider comes back to the app.
  static Future<bool> turnOn() async {
    if (await switchedOn) return true;
    if (await allowed) {
      try {
        await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(timeLimit: Duration(seconds: 20)),
        );
      } catch (_) {
        // refused, or no position yet
      }
    } else {
      await Geolocator.openLocationSettings();
    }
    return switchedOn;
  }

  /// Where the rider is, for the map. Null when it is not known; never opens a system dialog.
  static Future<Point?> current() async {
    try {
      if (!await allowed || !await switchedOn) return null;
      final last = await Geolocator.getLastKnownPosition();
      final fresh = last != null && DateTime.now().difference(last.timestamp) < const Duration(minutes: 1);
      final p = fresh
          ? last
          : await Geolocator.getCurrentPosition(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.medium,
                timeLimit: Duration(seconds: 15),
              ),
            );
      return (lat: p.latitude, lng: p.longitude);
    } catch (_) {
      return null;
    }
  }
}
