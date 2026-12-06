import 'package:flutter/foundation.dart';

import 'sfx_pool.dart';

/// Sound effects triggered by gameplay and UI events.
enum GameSfx {
  swordSlash('sword_slash.wav'),
  hit('hit.wav'),
  magicCast('magic_cast.wav'),
  magicHit('magic_hit.wav'),
  infernoCast('inferno_cast.wav'),
  infernoExplode('inferno_explode.wav'),
  barrierShatter('barrier_shatter.wav'),
  barrierRespawn('barrier_respawn.wav'),
  xpPickup('xp_pickup.wav'),
  levelUp('level_up.wav'),
  discovery('discovery.wav'),
  playerHurt('player_hurt.wav'),
  roundStart('round_start.wav');

  const GameSfx(this.assetName);
  final String assetName;
}

/// Abstraction over audio playback so game logic stays testable without native plugins.
abstract class AudioService {
  Future<void> init();
  void play(GameSfx sfx, {double volume = 1.0});
  Future<void> dispose();
}

/// Production audio service backed by Flame Audio.
class FlameAudioService implements AudioService {
  bool _initialized = false;
  bool _disabled = false;
  final SfxPool _pool = SfxPool();

  @override
  Future<void> init() async {
    if (_initialized || _disabled) return;
    _initialized = true;
    await _preload();
  }

  Future<void> _preload() async {
    try {
      await Future.wait(
        GameSfx.values.map((sfx) => _pool.preload(sfx.assetName)),
      );
    } catch (err) {
      debugPrint('Audio preload skipped: $err');
      _disabled = true;
    }
  }

  @override
  void play(GameSfx sfx, {double volume = 1.0}) {
    if (!_initialized || _disabled || volume <= 0.01) return;
    // Throttle high-frequency SFX (hits, XP blips) to keep audio clean.
    final minInterval = switch (sfx) {
      GameSfx.hit || GameSfx.magicHit || GameSfx.xpPickup => 45,
      _ => 0,
    };
    _pool.play(
      sfx.assetName,
      volume: volume.clamp(0.0, 1.0),
      minGapMs: minInterval,
    );
  }

  @override
  Future<void> dispose() => _pool.dispose();
}

/// No-op audio service for unit and widget tests.
class SilentAudioService implements AudioService {
  const SilentAudioService();

  @override
  Future<void> init() async {}

  @override
  void play(GameSfx sfx, {double volume = 1.0}) {}

  @override
  Future<void> dispose() async {}
}
