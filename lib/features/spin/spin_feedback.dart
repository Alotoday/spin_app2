import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';

/// Tick sounds while spinning + a chime and light haptic at the end.
/// Respects the global sound/haptics settings and the wheel's own sound switch.
class SpinFeedback {
  static const sounds = ['classic', 'wood', 'pop'];

  /// Widget tests have no audio plugin; they switch audio off here.
  static bool audioAvailable = true;

  final List<AudioPlayer> _pool = [];
  AudioPlayer? _win;
  int _next = 0;
  DateTime _lastTick = DateTime.fromMillisecondsSinceEpoch(0);
  String _soundId = 'classic';
  bool _ready = false;

  Future<void> prepare(String soundId) async {
    _soundId = sounds.contains(soundId) ? soundId : 'classic';
    if (!audioAvailable) return;
    try {
      if (_pool.isEmpty) {
        for (var i = 0; i < 4; i++) {
          final p = AudioPlayer()..setPlayerMode(PlayerMode.lowLatency);
          await p.setReleaseMode(ReleaseMode.stop);
          _pool.add(p);
        }
        _win = AudioPlayer();
      }
      for (final p in _pool) {
        await p.setSource(AssetSource('sounds/tick_$_soundId.wav'));
      }
      await _win?.setSource(AssetSource('sounds/win.wav'));
      _ready = true;
    } catch (_) {
      _ready = false; // audio is optional
    }
  }

  void tick({required bool sound, required bool haptics}) {
    final now = DateTime.now();
    if (now.difference(_lastTick).inMilliseconds < 45) return;
    _lastTick = now;
    if (haptics) unawaited(HapticFeedback.selectionClick());
    if (!sound || !_ready) return;
    final p = _pool[_next++ % _pool.length];
    unawaited(p.seek(Duration.zero).then((_) => p.resume()).catchError((_) {}));
  }

  void finish({required bool sound, required bool haptics}) {
    if (haptics) unawaited(HapticFeedback.mediumImpact());
    if (sound && _ready) unawaited(_win?.seek(Duration.zero).then((_) => _win?.resume()).catchError((_) {}));
  }

  Future<void> dispose() async {
    for (final p in _pool) {
      await p.dispose();
    }
    await _win?.dispose();
  }
}
