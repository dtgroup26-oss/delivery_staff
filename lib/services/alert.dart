import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:vibration/vibration.dart';

/// Built-in tones. The names match the backend's offer_tone.
const _tones = {
  'classic': 'offer_alert.wav',
  'bell': 'tone_bell.wav',
  'siren': 'tone_siren.wav',
  'beep': 'tone_beep.wav',
  'chime': 'tone_chime.wav',
};

/// Loud repeating ring and vibration while an offer is open.
class OfferAlert {
  AudioPlayer? _player;

  /// Counts start/stop, so a tone that finishes loading after stop() stays silent.
  int _session = 0;

  Future<void> start({String? tone, String? url}) async {
    final session = ++_session;
    unawaited(Vibration.vibrate(pattern: [0, 800, 500], repeat: 0).catchError((_) {}));
    try {
      final player = _player ??= AudioPlayer();
      await player.setAudioContext(
        AudioContext(
          android: const AudioContextAndroid(
            stayAwake: true,
            contentType: AndroidContentType.sonification,
            usageType: AndroidUsageType
                .alarm, // alarm volume: media volume is often turned low, and this also rings on silent
            audioFocus: AndroidAudioFocus.gainTransientExclusive,
          ),
        ),
      );
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(1);
      var loaded = false;
      if (url != null) {
        try {
          await player.setSource(UrlSource(url)).timeout(const Duration(seconds: 4));
          loaded = true;
        } catch (_) {
          // a broken upload must never leave the rider without a ring
        }
      }
      if (session != _session) return;
      if (!loaded) await player.setSource(AssetSource('sounds/${_tones[tone] ?? _tones['classic']}'));
      if (session == _session) await player.resume();
      if (session != _session) await player.stop();
    } catch (e) {
      debugPrint('Could not play the alert sound: $e');
    }
  }

  void stop() {
    _session++;
    unawaited(Vibration.cancel().catchError((_) {}));
    unawaited(_player?.stop().catchError((_) {}));
  }
}

final offerAlert = OfferAlert();
