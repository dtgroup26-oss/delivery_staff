import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/duty_service.dart';
import '../services/location.dart';
import '../services/location_queue.dart';
import '../services/storage.dart';

enum AuthStatus { loading, signedOut, signedIn }

/// The rider's session and profile. Also keeps location sharing in step with the duty status.
class AuthState extends ChangeNotifier with WidgetsBindingObserver {
  AuthState() {
    WidgetsBinding.instance.addObserver(this);
    api.onUnauthorized = (message) => unawaited(_endSession(message));
    FlutterForegroundTask.addTaskDataCallback(_onServiceData);
    unawaited(_restore());
  }

  AuthStatus status = AuthStatus.loading;
  Profile? profile;

  /// Shown on the login screen, e.g. "Your session has ended".
  String? loginMessage;

  bool _signingOut = false;
  bool _syncing = false, _syncAgain = false;

  bool get signedIn => status == AuthStatus.signedIn;
  bool get online => profile?.isOnline ?? false;

  Future<void> _restore() async {
    final message = await Storage.takeLogoutMessage();
    if (await Storage.token() == null) {
      loginMessage = message;
      status = AuthStatus.signedOut;
      notifyListeners();
      return;
    }
    try {
      final p = await api.me();
      status = AuthStatus.signedIn;
      setProfile(p);
    } catch (e) {
      if (e is ApiException && e.status == 401) return; // onUnauthorized handles it
      status = AuthStatus.signedIn; // no internet at start: keep the session, the screens try again
      notifyListeners();
    }
  }

  void setProfile(Profile p) {
    profile = p;
    notifyListeners();
    // the location service needs the admin's tone when the app is not running
    unawaited(Storage.setOfferTone(p.offerTone));
    unawaited(_syncService());
  }

  void clearLoginMessage() {
    if (loginMessage == null) return;
    loginMessage = null;
    notifyListeners();
  }

  Future<void> login(String server, String phone, String password) async {
    await Storage.setServer(server);
    final result = await api.login(phone.trim(), password);
    await Storage.setToken(result.token);
    loginMessage = null;
    status = AuthStatus.signedIn;
    setProfile(result.rider);
  }

  Future<void> refreshProfile() async {
    try {
      final p = await api.me();
      if (signedIn) setProfile(p);
    } catch (_) {
      // 401 is handled by onUnauthorized; otherwise keep what we have
    }
  }

  Future<void> logout() async {
    if (_signingOut) return;
    _signingOut = true;
    try {
      await DutyService.stopAndFlush();
      try {
        await api.logout(); // goes offline and forgets this phone
      } catch (_) {
        // no internet or already logged out: log out here anyway
      }
      await _clear(null);
    } finally {
      _signingOut = false;
    }
  }

  Future<void> _endSession(String? message) async {
    if (_signingOut || status == AuthStatus.signedOut) return;
    _signingOut = true;
    try {
      await _clear(message ?? 'Your session has ended. Please log in again.');
    } finally {
      _signingOut = false;
    }
  }

  Future<void> _clear(String? message) async {
    await DutyService.stop();
    await LocationQueue.clear();
    await Storage.setToken(null);
    profile = null;
    loginMessage = message;
    status = AuthStatus.signedOut;
    notifyListeners();
  }

  Future<void> _onServiceData(Object data) async {
    if (data == dutyLoggedOut) {
      await _endSession(await Storage.takeLogoutMessage());
    } else if (data == dutyWentOffline) {
      await refreshProfile();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && signedIn) unawaited(_onResume());
  }

  Future<void> _onResume() async {
    if (await Storage.token() == null) {
      // the location service ended the session while the app was away
      await _endSession(await Storage.takeLogoutMessage());
      return;
    }
    await refreshProfile();
  }

  Future<void> _syncService() async {
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        final p = profile;
        if (!signedIn || p == null) return;
        if (!p.isOnline) {
          await DutyService.stopAndFlush();
        } else if (await Location.allowed) {
          await DutyService.start(p.locationInterval);
        } else {
          // Permission removed while on duty: go off duty rather than take orders without GPS.
          profile = await api.setDuty(false);
          notifyListeners();
          _syncAgain = true;
        }
      } while (_syncAgain);
    } catch (e) {
      debugPrint('Could not update location sharing: $e');
    } finally {
      _syncing = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    FlutterForegroundTask.removeTaskDataCallback(_onServiceData);
    api.onUnauthorized = null;
    super.dispose();
  }
}
