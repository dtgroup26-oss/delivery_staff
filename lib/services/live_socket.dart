import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../models.dart';
import 'events.dart';
import 'storage.dart';

/// Live connection to /ws/rider. The token goes in the first message, not in the address (servers log
/// addresses). Pings every 25 s and reconnects with growing waits. Close code 4401 = login refused.
class LiveSocket {
  WebSocket? _ws;
  Timer? _ping, _retry;
  int _attempt = 0;

  /// Each start/stop gets a new number, so a connection still being opened knows it is outdated.
  int _session = 0;
  bool _running = false;

  void start() {
    if (_running) return;
    _running = true;
    _attempt = 0;
    unawaited(_connect(++_session));
  }

  void stop() {
    _running = false;
    _session++;
    _ping?.cancel();
    _retry?.cancel();
    unawaited(_ws?.close().catchError((_) {}));
    _ws = null;
  }

  Future<void> _connect(int session) async {
    final token = await Storage.token();
    final server = await Storage.server();
    if (token == null || session != _session) return;
    final WebSocket ws;
    try {
      ws = await WebSocket.connect(
        '${server.replaceFirst('http', 'ws')}/ws/rider',
      ).timeout(const Duration(seconds: 15));
    } catch (_) {
      _reconnectLater(session);
      return;
    }
    if (session != _session) {
      unawaited(ws.close());
      return;
    }
    _ws = ws;
    ws.add(jsonEncode({'type': 'auth', 'token': token}));
    _ping?.cancel();
    _ping = Timer.periodic(const Duration(seconds: 25), (_) => ws.add('ping'));
    ws.listen(
      (message) {
        if (session != _session || message is! String) return;
        try {
          final event = jsonDecode(message);
          if (event is! Json || event['type'] is! String) return;
          if (event['type'] == 'auth_ok') {
            _attempt = 0;
          } else {
            emitEvent(event);
          }
        } catch (_) {
          // not JSON, e.g. "pong"
        }
      },
      onError: (_) {},
      onDone: () {
        if (session != _session) return;
        _ping?.cancel();
        _ws = null;
        // 4401: logged out, password changed or switched off. The next API call shows the login screen.
        if (ws.closeCode != 4401) _reconnectLater(session);
      },
    );
  }

  void _reconnectLater(int session) {
    if (session != _session) return;
    final wait = min(30000, 1000 * (1 << _attempt)) + Random().nextInt(500);
    _attempt = min(_attempt + 1, 6);
    _retry = Timer(Duration(milliseconds: wait), () => _connect(session));
  }
}
