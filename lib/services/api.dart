import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models.dart';
import 'storage.dart';
import 'version.dart';

/// [status] is 0 when the server could not be reached.
class ApiException implements Exception {
  ApiException(this.status, this.message);
  final int status;
  final String message;

  /// The offer was taken, withdrawn or has ended.
  bool get isGone => status == 404 || status == 409 || status == 410;

  @override
  String toString() => message;
}

String errorMessage(Object e) => e is ApiException ? e.message : 'Something went wrong.';

String? _detail(Object? body) {
  final detail = body is Json ? body['detail'] : null;
  if (detail is String) return detail;
  // FastAPI validation errors: [{msg, loc, …}]
  if (detail is List && detail.isNotEmpty && detail.first is Json) return asText(detail.first['msg']);
  return null;
}

class Api {
  http.Client client = http.Client();

  /// Set by the app: a refused login logs the rider out.
  void Function(String message)? onUnauthorized;

  static const _timeout = Duration(seconds: 20);

  Future<Object?> _send(
    String method,
    String path, {
    Object? body,
    bool auth = true,
    bool reportUnauthorized = true,
  }) async {
    final request = http.Request(method, Uri.parse('${await Storage.server()}/api/v1$path'));
    request.headers['Accept'] = 'application/json';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }
    if (auth) {
      final token = await Storage.token();
      if (token == null) throw ApiException(401, 'Please log in again.');
      request.headers['Authorization'] = 'Bearer $token';
    }

    final http.Response res;
    try {
      res = await (() async => http.Response.fromStream(await client.send(request)))().timeout(_timeout);
    } on TimeoutException {
      throw ApiException(0, 'The server is taking too long. Check your internet.');
    } catch (_) {
      throw ApiException(0, 'No connection to the server. Check your internet.');
    }

    Object? data;
    try {
      data = jsonDecode(utf8.decode(res.bodyBytes));
    } catch (_) {
      data = null;
    }
    if (res.statusCode < 200 || res.statusCode >= 300) {
      final message = _detail(data) ?? 'Something went wrong (error ${res.statusCode}).';
      if (res.statusCode == 401 && auth && reportUnauthorized) onUnauthorized?.call(message);
      throw ApiException(res.statusCode, message);
    }
    return data;
  }

  Future<Json> _json(String method, String path, {Object? body, bool auth = true}) async {
    final data = await _send(method, path, body: body, auth: auth);
    if (data is Json) return data;
    throw ApiException(0, 'The server sent an unexpected answer.');
  }

  Future<({String token, Profile rider})> login(String phone, String password) async {
    final j = await _json(
      'POST',
      '/rider/auth/login',
      auth: false,
      body: {'phone': phone, 'password': password, 'app_version': appVersion()},
    );
    return (token: asString(j['access_token']), rider: Profile.fromJson(j['rider'] as Json));
  }

  Future<Profile> me() async =>
      Profile.fromJson(await _json('GET', '/rider/me?app_version=${Uri.encodeQueryComponent(appVersion())}'));

  /// Returns whether the server can really send push to this phone.
  Future<bool> setPushToken(String token) async =>
      (await _json('PUT', '/rider/push-token', body: {'token': token}))['push'] == true;

  Future<void> logout() => _send('POST', '/rider/auth/logout', reportUnauthorized: false);

  Future<Profile> setDuty(bool online) async =>
      Profile.fromJson(await _json('PUT', '/rider/duty', body: {'online': online}));

  /// Returns whether the server still has the rider online.
  Future<bool> sendLocation(List<Json> points) async =>
      (await _json('POST', '/rider/location', body: {'points': points}))['is_online'] != false;

  Future<Offer?> currentOffer() async {
    final offer = (await _json('GET', '/rider/offers/current'))['offer'];
    return offer is Json ? Offer.fromJson(offer) : null;
  }

  Future<Order> acceptOffer(int id) => _order('POST', '/rider/offers/$id/accept');
  Future<void> rejectOffer(int id, String reason) =>
      _send('POST', '/rider/offers/$id/reject', body: {'reason': reason});

  Future<Order> _order(String method, String path, [Object? body]) async =>
      Order.fromJson(await _json(method, path, body: body));

  Future<List<Order>> activeOrders() async {
    final data = await _send('GET', '/rider/orders/active');
    return data is List ? data.whereType<Json>().map(Order.fromJson).toList() : [];
  }

  Future<Order> order(int id) => _order('GET', '/rider/orders/$id');
  Future<RouteInfo> orderRoute(int id) async =>
      RouteInfo.fromJson(await _json('GET', '/rider/orders/$id/route'));
  Future<RoutePlan> routePlan() async => RoutePlan.fromJson(await _json('GET', '/rider/route-plan'));
  Future<Order> arrived(int id) => _order('POST', '/rider/orders/$id/arrived');
  Future<Order> pickedUp(int id) => _order('POST', '/rider/orders/$id/picked-up');
  Future<Order> delivered(int id, String? otp) => _order('POST', '/rider/orders/$id/delivered', {'otp': otp});
  Future<Order> failed(int id, String reason) =>
      _order('POST', '/rider/orders/$id/failed', {'reason': reason});
  Future<HistoryPage> history(int page) async =>
      HistoryPage.fromJson(await _json('GET', '/rider/orders/history?page=$page&limit=20'));
  Future<Stats> stats() async => Stats.fromJson(await _json('GET', '/rider/stats'));
}

final api = Api();
