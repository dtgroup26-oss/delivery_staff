import 'package:android_intent_plus/android_intent.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';

Future<bool> openLink(String url) async {
  try {
    return await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}

Future<bool> call(String phone) => openLink('tel:${Uri.encodeComponent(phone)}');

/// Opens Google Maps straight in turn-by-turn navigation, in two-wheeler mode for bikes and scooters.
/// Without Google Maps, the web directions open instead.
Future<void> navigateTo(double lat, double lng, String? vehicleType) async {
  final twoWheeler = RegExp('bike|scooter|motor|two', caseSensitive: false).hasMatch(vehicleType ?? 'bike');
  if (await openLink('google.navigation:q=$lat,$lng&mode=${twoWheeler ? 'l' : 'd'}')) return;
  await openLink(
    'https://www.google.com/maps/dir/?api=1&destination=$lat,$lng'
    '&travelmode=${twoWheeler ? 'two-wheeler' : 'driving'}&dir_action=navigate',
  );
}

/// Makes a Google Maps link start navigating instead of showing the preview.
String withNavigateAction(String url) =>
    url.contains('dir_action=') ? url : '$url${url.contains('?') ? '&' : '?'}dir_action=navigate';

Future<void> openBatterySettings() async {
  try {
    await const AndroidIntent(action: 'android.settings.IGNORE_BATTERY_OPTIMIZATION_SETTINGS').launch();
  } catch (_) {
    await openAppSettings();
  }
}
