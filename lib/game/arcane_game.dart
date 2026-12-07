import 'dart:async';
import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/sprite.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, KeyEventResult;
import 'package:flutter/services.dart';

import 'arcane_components.dart';
import 'audio_service.dart';
import 'game_config.dart';
import 'game_models.dart';
import 'game_persistence.dart';
import 'windows_audio_stub.dart'
    if (dart.library.io) 'windows_audio_ffi.dart'
    as windows_audio;

part 'arcane_game_effects.dart';
part 'arcane_game_lifecycle.dart';
part 'arcane_game_systems.dart';

/// Core Flame game driving Arcane Sword & Sorcery V1.
class ArcaneGame extends FlameGame with ChangeNotifier, KeyboardEvents {
  ArcaneGame({
    this.onStateChanged,
    AudioService? audioService,
    GamePersistence? persistence,
    Random? random,
  }) : _audio =
           audioService ??
           windows_audio.createWindowsAudioService() ??
           FlameAudioService(),
       _persistence = persistence ?? SharedPreferencesGamePersistence(),
       _random = random ?? Random(),
       super(
         camera: CameraComponent.withFixedResolution(width: 1920, height: 1080),
       );

  static const arenaSize = Size(5760, 3240);
  static const arenaCenter = Offset(2880, 1620);

  final void Function(HudState state)? onStateChanged;
  final AudioService _audio;
  final GamePersistence _persistence;
  final Random _random;

  late PlayerComponent player;
  final List<EnemyComponent> enemies = [];
  final Map<int, List<EnemyComponent>> _enemyGrid = {};
  final List<ProjectileComponent> projectiles = [];
  final List<ProjectileComponent> _projectilePool = [];
  final List<ImpactBurstComponent> _impactBurstPool = [];
  final List<InfernoExplosionComponent> _infernoExplosionPool = [];
  final List<ScorchMarkComponent> _scorchMarkPool = [];
  final List<XpGemComponent> gems = [];
  final List<DiscoveryComponent> discoveries = [];
  final List<FloatingTextComponent> _damageTexts = [];

  // Sprites & animation frames
  Sprite? playerSprite;
  List<Sprite> playerFrames = [];
  List<Sprite> slashFrames = [];
  final Map<EnemyType, Sprite> enemySprites = {};
  final Map<EnemyType, List<Sprite>> enemyFrames = {};
  List<Sprite> magicBoltFrames = [];
  List<Sprite> magicImpactFrames = [];
  List<Sprite> infernoBoltFrames = [];
  List<Sprite> infernoExplosionFrames = [];
  List<Sprite> enemyBoltFrames = [];
  List<Sprite> shrineFrames = [];
  List<Sprite> floorTiles = [];
  Sprite? scorchSprite;
  Sprite? xpSprite;

  // Persistent settings & scores
  int highScore = 0;
  int bestKills = 0;
  int bestTimeSeconds = 0;
  double masterVolume = 1.0;
  bool touchControlsEnabled = _defaultTouchControls();

  // Run state
  bool running = false;
  bool won = false;
  final Vector2 joystickInput = Vector2.zero();
  int round = 1;
  int roundTimeRemaining = GameConfig.roundDurationSeconds;
  int elapsedSeconds = 0;
  int elapsedMinutes = 0;
  int kills = 0;
  int level = 1;
  int xp = 0;
  int xpForNextLevel = GameConfig.initialXpRequirement;
  int pendingLevelUps = 0;

  // Player combat stats
  double playerHealth = 100;
  double playerMaxHealth = 100;
  double moveSpeed = 320;
  double xpPickupRadius = 192;
  double healthRegen = 0;
  double damageReduction = 0;

  double swordDamage = 10;
  double swordCooldown = 1.0;
  double swordReach = 96;

  double magicDamage = 8;
  double magicCooldown = 1.5;
  int magicProjectiles = 1;
  bool hasMagic = false;
  bool hasStrongerSword = false;
  bool hasBarrier = false;
  bool hasInferno = false;

  double infernoCooldown = 2.5;
  double infernoDamage = 18;

  double barrierHealth = 60;
  double barrierMaxHealth = 60;
  bool barrierBroken = false;
  double barrierRespawnTimer = 0;
  double barrierHitFlash = 0;
  double barrierShatterTimer = 0;
  double barrierRespawnAnimTimer = 0;

  final Map<String, int> upgradeLevels = {};
  List<Upgrade> offeredUpgrades = [];

  // Internal timers
  double animClock = 0;
  double _spawnAccumulator = 0;
  double _roundAccumulator = 0;
  double _magicAccumulator = 0;
  double _infernoAccumulator = 0;
  double _elapsedAccumulator = 0;
  double _breatherRemaining = 0;
  double _roundBannerRemaining = 0;
  String? _discoveryBannerText;
  double _discoveryBannerTimer = 0;

  // Cast windup state (Basic Magic: 0.1s glow then release; Inferno: 0.2s windup then release)
  bool _magicCasting = false;
  double _magicCastTimer = 0;
  bool _infernoCasting = false;
  double _infernoCastTimer = 0;

  // Screen shake state
  double _shakeIntensity = 0;
  double _shakeDuration = 0;
  double _shakeTimer = 0;

  // UI sync throttle
  double _uiSyncAccumulator = 0;
  bool _upgradeModalOpen = false;
  String? persistenceError;
  int _runSequence = 0;

  double get breatherRemaining => _breatherRemaining;
  bool get pausedForUpgrade =>
      _upgradeModalOpen || overlays.isActive(GameOverlays.upgrade);

  void _showOverlay(String name) {
    if (overlays.registeredOverlays.contains(name)) {
      overlays.add(name);
    }
  }

  void _rebuildEnemyGrid() {
    for (final bucket in _enemyGrid.values) {
      bucket.clear();
    }

    for (final enemy in enemies) {
      if (!enemy.active) continue;
      enemy.separationSnapshot.setFrom(enemy.position);
      final cellX = (enemy.position.x / 96).floor();
      final cellY = (enemy.position.y / 96).floor();
      final key = cellX * 40 + cellY;
      var bucket = _enemyGrid[key];
      if (bucket == null) {
        bucket = <EnemyComponent>[];
        _enemyGrid[key] = bucket;
      }
      bucket.add(enemy);
    }
  }

  void applyEnemySeparation(EnemyComponent enemy, double dt) {
    const minDistance = 84.0;
    const minDistanceSquared = minDistance * minDistance;
    final snapshot = enemy.separationSnapshot;
    final cellX = (snapshot.x / 96).floor();
    final cellY = (snapshot.y / 96).floor();
    final force = enemy.separationOffset..setZero();
    var neighborCount = 0;

    for (var x = cellX - 1; x <= cellX + 1; x++) {
      for (var y = cellY - 1; y <= cellY + 1; y++) {
        final bucket = _enemyGrid[x * 40 + y];
        if (bucket == null) continue;
        for (final neighbor in bucket) {
          if (identical(enemy, neighbor)) continue;
          final dx = snapshot.x - neighbor.separationSnapshot.x;
          final dy = snapshot.y - neighbor.separationSnapshot.y;
          final distanceSquared = dx * dx + dy * dy;
          if (distanceSquared >= minDistanceSquared) continue;

          neighborCount++;
          if (distanceSquared == 0) {
            force.x += enemy.poolIndex < neighbor.poolIndex ? -1 : 1;
            continue;
          }

          final distance = sqrt(distanceSquared);
          final strength = (minDistance - distance) / minDistance;
          force.x += (dx / distance) * strength;
          force.y += (dy / distance) * strength;
        }
      }
    }

    if (neighborCount == 0 || force.length2 == 0) return;
    final strength = (force.length / neighborCount).clamp(0.0, 1.0);
    force.normalize();
    enemy.position.addScaled(force, 100 * strength * dt);
  }

  void _hideOverlay(String name) {
    overlays.remove(name);
  }

  static bool _defaultTouchControls() {
    if (kIsWeb) return false;
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  /// Captures an immutable snapshot of current game state for Riverpod UI consumers.
  HudState toHudState() {
    return HudState(
      running: running,
      won: won,
      isPaused: paused,
      highScore: highScore,
      bestKills: bestKills,
      bestTimeSeconds: bestTimeSeconds,
      masterVolume: masterVolume,
      touchControlsEnabled: touchControlsEnabled,
      round: round,
      roundTimeRemaining: roundTimeRemaining,
      elapsedSeconds: elapsedSeconds,
      kills: kills,
      level: level,
      xp: xp,
      xpForNextLevel: xpForNextLevel,
      playerHealth: playerHealth,
      playerMaxHealth: playerMaxHealth,
      hasMagic: hasMagic,
      hasStrongerSword: hasStrongerSword,
      hasBarrier: hasBarrier,
      hasInferno: hasInferno,
      barrierHealth: barrierHealth,
      barrierMaxHealth: barrierMaxHealth,
      barrierBroken: barrierBroken,
      barrierRespawnTimer: barrierRespawnTimer,
      breatherRemaining: _breatherRemaining,
      discoveryBannerText: _discoveryBannerText,
      offeredUpgrades: List.unmodifiable(offeredUpgrades),
      upgradeLevels: Map.unmodifiable(upgradeLevels),
    );
  }

  void _emitState() {
    notifyListeners();
    onStateChanged?.call(toHudState());
  }

  void refreshUi() => _emitState();

  void playSfx(GameSfx sfx) {
    _audio.play(sfx, volume: masterVolume);
  }

  void triggerShake({required double intensity, required double duration}) {
    if (intensity >= _shakeIntensity || _shakeTimer <= 0) {
      _shakeIntensity = intensity;
      _shakeDuration = duration;
      _shakeTimer = duration;
    }
  }

  @override
  Color backgroundColor() => const Color(0xFF161C18);

  @override
  Future<void> onLoad() async {
    camera.viewfinder.zoom = 1;
    await _loadSprites();
    if (!await _audio.init()) {
      debugPrint('All audio backends unavailable; continuing without audio.');
    }

    final records = await _persistence.loadBestRecords();
    highScore = records.highScore;
    bestKills = records.kills;
    bestTimeSeconds = records.timeSeconds;
    final settings = await _persistence.loadSettings(
      defaultTouchControls: _defaultTouchControls(),
    );
    masterVolume = settings.masterVolume;
    touchControlsEnabled = settings.touchControlsEnabled;
    _emitState();
  }

  @override
  void onRemove() {
    unawaited(_audio.dispose());
    super.onRemove();
  }

  Future<void> _loadSprites() async {
    await Future.wait([
      Sprite.load('player.png').then((s) => playerSprite = s),
      _loadSheetFrames(
        'player_sheet.png',
        16,
        16,
        6,
      ).then((f) => playerFrames = f),
      _loadSheetFrames(
        'sword_slash.png',
        32,
        32,
        2,
      ).then((f) => slashFrames = f),
      Sprite.load('swarmer.png')
          .then((s) => enemySprites[EnemyType.swarmer] = s),
      Sprite.load('bruiser.png')
          .then((s) => enemySprites[EnemyType.bruiser] = s),
      Sprite.load('caster.png').then((s) => enemySprites[EnemyType.caster] = s),
      _loadSheetFrames(
        'swarmer_sheet.png',
        16,
        16,
        2,
      ).then((f) => enemyFrames[EnemyType.swarmer] = f),
      _loadSheetFrames(
        'bruiser_sheet.png',
        20,
        20,
        2,
      ).then((f) => enemyFrames[EnemyType.bruiser] = f),
      _loadSheetFrames(
        'caster_sheet.png',
        16,
        16,
        2,
      ).then((f) => enemyFrames[EnemyType.caster] = f),
      _loadSheetFrames(
        'magic_bolt.png',
        16,
        16,
        4,
      ).then((f) => magicBoltFrames = f),
      _loadSheetFrames(
        'magic_impact.png',
        16,
        16,
        3,
      ).then((f) => magicImpactFrames = f),
      _loadSheetFrames(
        'inferno_bolt.png',
        16,
        16,
        4,
      ).then((f) => infernoBoltFrames = f),
      _loadSheetFrames(
        'inferno_explosion.png',
        32,
        32,
        6,
      ).then((f) => infernoExplosionFrames = f),
      _loadSheetFrames(
        'enemy_bolt.png',
        16,
        16,
        2,
      ).then((f) => enemyBoltFrames = f),
      _loadSheetFrames('shrines.png', 24, 24, 4).then((f) => shrineFrames = f),
      _loadSheetFrames(
        'floor_tiles.png',
        16,
        16,
        4,
      ).then((f) => floorTiles = f),
      Sprite.load('scorch_mark.png').then((s) => scorchSprite = s),
      Sprite.load('xp.png').then((s) => xpSprite = s),
    ]);
  }

  Future<List<Sprite>> _loadSheetFrames(
    String path,
    double frameW,
    double frameH,
    int count,
  ) async {
    final image = await images.load(path);
    final sheet = SpriteSheet(image: image, srcSize: Vector2(frameW, frameH));
    return List.generate(count, (i) => sheet.getSprite(0, i));
  }

  @override
  KeyEventResult onKeyEvent(
    KeyEvent event,
    Set<LogicalKeyboardKey> keysPressed,
  ) {
    if (event is KeyDownEvent) {
      if (event.logicalKey == LogicalKeyboardKey.escape ||
          event.logicalKey == LogicalKeyboardKey.keyP) {
        if (running && !pausedForUpgrade) {
          togglePause();
          return KeyEventResult.handled;
        }
      }
      if (pausedForUpgrade && offeredUpgrades.isNotEmpty) {
        final index = switch (event.logicalKey) {
          LogicalKeyboardKey.digit1 => 0,
          LogicalKeyboardKey.digit2 => 1,
          LogicalKeyboardKey.digit3 => 2,
          _ => -1,
        };
        if (index >= 0 && index < offeredUpgrades.length) {
          chooseUpgrade(offeredUpgrades[index]);
          return KeyEventResult.handled;
        }
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  void lifecycleStateChange(AppLifecycleState state) {
    super.lifecycleStateChange(state);
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      pauseOnFocusLoss();
    } else if (state == AppLifecycleState.resumed) {
      unawaited(HardwareKeyboard.instance.syncKeyboardState());
    }
  }

  @override
  void update(double dt) {
    if (running) _rebuildEnemyGrid();
    super.update(dt);
    if (!running) return;

    animClock += dt;

    if (_roundBannerRemaining > 0) {
      _roundBannerRemaining -= dt;
      if (_roundBannerRemaining <= 0) {
        _roundBannerRemaining = 0;
        _hideOverlay(GameOverlays.roundBanner);
      }
    }

    if (_discoveryBannerTimer > 0) {
      _discoveryBannerTimer -= dt;
      if (_discoveryBannerTimer <= 0) {
        _discoveryBannerTimer = 0;
        _discoveryBannerText = null;
      }
    }

    // Round progression & breather handling
    if (_breatherRemaining > 0) {
      _breatherRemaining = max(0, _breatherRemaining - dt);
    } else {
      _elapsedAccumulator += dt;
      while (_elapsedAccumulator >= 1.0) {
        _elapsedAccumulator -= 1.0;
        elapsedSeconds++;
        elapsedMinutes = elapsedSeconds ~/ 60;
      }

      _roundAccumulator += dt;
      if (_roundAccumulator >= GameConfig.roundDurationSeconds) {
        _roundAccumulator -= GameConfig.roundDurationSeconds;
        if (round >= GameConfig.maxRounds) {
          winRun();
          return;
        }
        round++;
        _breatherRemaining = GameConfig.roundBreatherSeconds;
        _roundBannerRemaining = GameConfig.roundBannerSeconds;
        _showOverlay(GameOverlays.roundBanner);
        playSfx(GameSfx.roundStart);
      }

      // Enemy spawner (pauses during breather and when alive cap is reached)
      _spawnAccumulator += dt;
      final spawnRate =
          GameConfig.baseSpawnRate + (round - 1) * GameConfig.spawnRatePerRound;
      final spawnInterval = 1.0 / spawnRate;
      var spawnedThisFrame = 0;
      while (_spawnAccumulator >= spawnInterval &&
          spawnedThisFrame < GameConfig.maxSpawnsPerFrame) {
        _spawnAccumulator -= spawnInterval;
        _trySpawnEnemy();
        spawnedThisFrame++;
      }
    }
    roundTimeRemaining = (GameConfig.roundDurationSeconds - _roundAccumulator)
        .ceil();

    playerHealth = min(playerMaxHealth, playerHealth + healthRegen * dt);

    final movementKeys = HardwareKeyboard.instance.logicalKeysPressed;
    player.updateMovement(movementKeys, joystickInput, moveSpeed, dt);
    player.updateSword(dt);
    _updateMagic(dt);
    _updateInferno(dt);
    _updateBarrier(dt);
    _updateTouchDamage();
    _collectGems(dt);
    _checkDiscoveries();
    _relocateFarEnemies();
    _updateCamera(dt);

    _uiSyncAccumulator += dt;
    if (_uiSyncAccumulator >= 0.08) {
      _uiSyncAccumulator = 0;
      _emitState();
    }
  }

  void _updateCamera(double dt) {
    final target = player.position.clone();
    if (_shakeTimer > 0) {
      _shakeTimer = max(0, _shakeTimer - dt);
      final decay = _shakeDuration > 0 ? _shakeTimer / _shakeDuration : 0.0;
      final amp = _shakeIntensity * decay;
      target.x += (_random.nextDouble() * 2 - 1) * amp;
      target.y += (_random.nextDouble() * 2 - 1) * amp;
    }
    camera.viewfinder.position = target;
  }
}
