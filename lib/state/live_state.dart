import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../screens/offer_screen.dart';
import '../screens/order_screen.dart';
import '../services/api.dart';
import '../services/events.dart';
import '../services/live_socket.dart';
import '../services/notifications.dart';
import 'auth_state.dart';

/// Everything live: the connection, the 10 s check, push and the offer screen. An offer can arrive in
/// several ways; all of them end in [showOffer], which shows each offer once.
class LiveState extends ChangeNotifier with WidgetsBindingObserver {
  LiveState(this.auth, this.navigator) {
    WidgetsBinding.instance.addObserver(this);
    auth.addListener(_update);
    _events = appEvents.listen(_onEvent);
    unawaited(
      setupNotifications(_onNotificationTap).whenComplete(() {
        _notificationsReady = true;
        _update();
      }),
    );
    _update();
  }

  final AuthState auth;
  final GlobalKey<NavigatorState> navigator;
  final _socket = LiveSocket();
  late final StreamSubscription<Json> _events;
  Timer? _poll, _toastTimer;

  String? toast;
  bool _foreground = true;
  bool _notificationsReady = false;
  bool _pushRequested = false;
  Json? _pendingTap;

  Offer? _offer;
  Route<void>? _offerRoute;
  bool _responding = false;
  final _handled = <int>{}; // offers already answered, expired or withdrawn

  void showToast(String message) {
    toast = message;
    _toastTimer?.cancel();
    _toastTimer = Timer(const Duration(seconds: 4), hideToast);
    notifyListeners();
  }

  void hideToast() {
    _toastTimer?.cancel();
    if (toast == null) return;
    toast = null;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // "inactive" is only a system dialog or the notification shade on top
    if (state == AppLifecycleState.inactive) return;
    _foreground = state == AppLifecycleState.resumed;
    _update();
  }

  /// Starts and stops the live parts to match the login, duty and foreground state.
  void _update() {
    if (auth.signedIn && _foreground) {
      _socket.start();
    } else {
      _socket.stop();
    }

    if (auth.signedIn && auth.online && _foreground) {
      if (_poll == null) {
        _poll = Timer.periodic(const Duration(seconds: 10), (_) => checkOffer());
        unawaited(checkOffer());
      }
    } else {
      _poll?.cancel();
      _poll = null;
    }

    if (auth.status == AuthStatus.signedOut) {
      _pushRequested = false;
      _closeOfferScreen();
      // back to the login screen from wherever the rider was
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!auth.signedIn) navigator.currentState?.popUntil((r) => r.isFirst);
      });
    } else if (auth.signedIn && _notificationsReady) {
      if (!_pushRequested) {
        _pushRequested = true;
        unawaited(registerPush());
      }
      final tap = _pendingTap;
      _pendingTap = null;
      if (tap != null) _onNotificationTap(tap);
    }
  }

  Future<void> checkOffer() async {
    if (!auth.signedIn) return;
    try {
      final offer = await api.currentOffer();
      if (offer != null) {
        showOffer(offer);
      } else if (_offer != null && !_responding) {
        _finishOffer(_offer!.offerId, 'The offer is no longer available.');
      }
    } catch (_) {
      // the next check tries again
    }
  }

  void showOffer(Offer offer) {
    if (!auth.signedIn || _handled.contains(offer.offerId) || _offer?.offerId == offer.offerId) return;
    final deadline = offer.deadline(DateTime.now());
    if (deadline.difference(DateTime.now()) <= const Duration(milliseconds: 500)) return;
    final nav = navigator.currentState;
    if (nav == null) return;
    _closeOfferScreen();
    unawaited(clearOfferNotification()); // the offer screen rings from here on
    _offer = offer;
    final route = MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => OfferScreen(
        key: ValueKey(offer.offerId),
        offer: offer,
        deadline: deadline,
        tone: auth.profile?.offerTone,
        toneUrl: auth.profile?.offerToneUrl,
        onAccept: () => _accept(offer),
        onReject: (reason) => _reject(offer, reason),
        onExpire: () => _finishOffer(offer.offerId, 'The offer timed out.'),
      ),
    );
    _offerRoute = route;
    unawaited(nav.push(route));
  }

  void _closeOfferScreen() {
    final route = _offerRoute;
    _offer = null;
    _offerRoute = null;
    if (route != null && route.isActive) route.navigator?.removeRoute(route);
  }

  void _finishOffer(int offerId, [String? message]) {
    _handled.add(offerId);
    unawaited(clearOfferNotification());
    if (_offer?.offerId == offerId) _closeOfferScreen();
    if (message != null) showToast(message);
  }

  Future<void> _accept(Offer offer) async {
    _responding = true;
    try {
      final order = await api.acceptOffer(offer.offerId);
      _finishOffer(offer.offerId, 'Order ${offer.orderNumber} accepted.');
      unawaited(clearNotifications());
      emitEvent(ordersChanged);
      openOrder(order.id == 0 ? offer.orderId : order.id);
    } on ApiException catch (e) {
      if (!e.isGone) rethrow;
      _finishOffer(offer.offerId, e.message);
      emitEvent(ordersChanged);
    } finally {
      _responding = false;
    }
  }

  Future<void> _reject(Offer offer, String reason) async {
    _responding = true;
    try {
      await api.rejectOffer(offer.offerId, reason);
      _finishOffer(offer.offerId, 'Offer rejected.');
      unawaited(clearNotifications());
    } on ApiException catch (e) {
      if (!e.isGone) rethrow;
      _finishOffer(offer.offerId, e.message);
    } finally {
      _responding = false;
    }
  }

  void openOrder(int id) =>
      navigator.currentState?.push(MaterialPageRoute<void>(builder: (_) => OrderScreen(orderId: id)));

  void _onEvent(Json e) {
    final number = asText(e['order_number']);
    final order = number == null ? 'Order' : 'Order $number';
    switch (e['type']) {
      case 'new_offer':
        final complete =
            e['offer_id'] is int &&
            e['order_id'] is int &&
            (e['expires_at'] != null || e['seconds_left'] is num);
        complete ? showOffer(Offer.fromJson(e)) : unawaited(checkOffer());
      case 'offer_expired' || 'offer_cancelled':
        final id = asInt(e['offer_id']) ?? _offer?.offerId;
        if (id == null) return;
        final open = _offer?.offerId == id;
        _finishOffer(
          id,
          !open
              ? null
              : e['type'] == 'offer_expired'
              ? 'The offer expired.'
              : 'The offer was withdrawn.',
        );
      case 'order_cancelled':
        showToast(asText(e['message']) ?? '$order was cancelled.');
      case 'order_removed':
        showToast(asText(e['message']) ?? '$order was moved to another rider.');
      case 'order_assigned':
        showToast('$order assigned to you.');
      case 'order_ready':
        showToast('$order is ready for pickup.');
    }
  }

  void _onNotificationTap(Json event) {
    if (!auth.signedIn) {
      _pendingTap = event; // opened from a notification: wait until the session is restored
      return;
    }
    final type = event['type'];
    if (type == 'new_offer' || type == 'offer_expired' || type == 'offer_cancelled') {
      unawaited(checkOffer());
      return;
    }
    emitEvent(ordersChanged);
    final id = asInt(event['order_id'] ?? event['id']);
    if (id != null && type != 'order_removed' && type != 'order_cancelled') openOrder(id);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    auth.removeListener(_update);
    unawaited(_events.cancel());
    _poll?.cancel();
    _toastTimer?.cancel();
    _socket.stop();
    super.dispose();
  }
}
