import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _builtInServer = String.fromEnvironment(
  'RIDER_API_URL',
  defaultValue: 'https://api.freshandsafeonline.com',
);

/// Accepts the server root or the full API address ("…/api/v1").
String normalizeServerUrl(String url) {
  var u = url.trim();
  if (u.isEmpty) return u;
  if (!RegExp('^https?://', caseSensitive: false).hasMatch(u)) u = 'https://$u';
  u = u.replaceFirst(RegExp(r'/+$'), '');
  u = u.replaceFirst(RegExp(r'/api/v1$', caseSensitive: false), '');
  return u.replaceFirst(RegExp(r'/+$'), '');
}

/// Saved values. The location service runs in its own isolate and shares them with the app, so
/// nothing is cached here: a cached copy would miss changes made by the other side.
abstract final class Storage {
  static const _tokenKey = 'rider_token';
  static const _serverKey = 'rider_server_url';
  static const _logoutMessageKey = 'rider_logout_message';
  static const _backgroundAskedKey = 'bg_location_asked';
  static const _pushKey = 'push_registered';
  static const _toneKey = 'offer_tone';
  static const _notifiedKey = 'bg_offer_notified';

  static const _secure = FlutterSecureStorage();
  static SharedPreferencesAsync get _prefs => SharedPreferencesAsync();

  static String get defaultServer => normalizeServerUrl(_builtInServer);

  /// Release builds always use the built-in address, so riders cannot be sent to a fake server.
  static Future<String> server() async {
    final saved = kDebugMode ? await _prefs.getString(_serverKey) : null;
    return saved == null || saved.isEmpty ? defaultServer : normalizeServerUrl(saved);
  }

  static Future<void> setServer(String url) => _prefs.setString(_serverKey, normalizeServerUrl(url));

  static Future<String?> token() async {
    try {
      return await _secure.read(key: _tokenKey);
    } catch (_) {
      return null;
    }
  }

  static Future<void> setToken(String? token) =>
      token == null ? _secure.delete(key: _tokenKey) : _secure.write(key: _tokenKey, value: token);

  /// Shown on the login screen after the server ended the session.
  static Future<void> setLogoutMessage(String message) => _prefs.setString(_logoutMessageKey, message);

  static Future<String?> takeLogoutMessage() async {
    final message = await _prefs.getString(_logoutMessageKey);
    if (message != null) await _prefs.remove(_logoutMessageKey);
    return message;
  }

  static Future<bool> backgroundAsked() async => await _prefs.getBool(_backgroundAskedKey) ?? false;
  static Future<void> markBackgroundAsked() => _prefs.setBool(_backgroundAskedKey, true);

  /// With working push the server's notification rings, so the location service stays quiet.
  static Future<bool> pushRegistered() async => await _prefs.getBool(_pushKey) ?? false;
  static Future<void> setPushRegistered(bool value) => _prefs.setBool(_pushKey, value);

  static Future<String?> offerTone() => _prefs.getString(_toneKey);
  static Future<void> setOfferTone(String? tone) => _prefs.setString(_toneKey, tone ?? 'classic');

  static Future<int?> notifiedOffer() => _prefs.getInt(_notifiedKey);
  static Future<void> setNotifiedOffer(int id) => _prefs.setInt(_notifiedKey, id);
}
