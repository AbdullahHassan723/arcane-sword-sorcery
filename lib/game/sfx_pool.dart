import 'dart:async';

import 'package:flame_audio/flame_audio.dart';
import 'package:flutter/foundation.dart';

/// Reuses a small set of players per sound effect instead of creating a new
/// player on every play.
class SfxPool {
  final Map<String, AudioPool> _pools = {};
  final Map<String, int> _lastPlayedMs = {};
  final Stopwatch _clock = Stopwatch()..start();

  /// Loads a pool for [file] (relative to assets/audio/). Call once per sound
  /// while the game loads, before the first [play].
  Future<void> preload(
    String file, {
    int minPlayers = 2,
    int maxPlayers = 6,
  }) async {
    if (_pools.containsKey(file)) return;
    _pools[file] = await FlameAudio.createPool(
      file,
      minPlayers: minPlayers,
      maxPlayers: maxPlayers,
    );
  }

  /// Plays [file] at [volume] (0.0 to 1.0). Repeats of the same sound closer
  /// than [minGapMs] are skipped so a swarm of hits doesn't become a wall of
  /// noise.
  void play(String file, {double volume = 1.0, int minGapMs = 50}) {
    final now = _clock.elapsedMilliseconds;
    final last = _lastPlayedMs[file];
    if (last != null && now - last < minGapMs) return;
    _lastPlayedMs[file] = now;
    final pool = _pools[file];
    if (pool == null) return;
    unawaited(_start(pool, file, volume));
  }

  Future<void> _start(AudioPool pool, String file, double volume) async {
    try {
      await pool.start(volume: volume);
    } catch (err) {
      debugPrint('Audio playback failed for $file: $err');
    }
  }

  Future<void> dispose() async {
    await Future.wait(_pools.values.map((pool) => pool.dispose()));
    _pools.clear();
    _lastPlayedMs.clear();
  }
}
