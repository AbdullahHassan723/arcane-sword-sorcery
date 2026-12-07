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
import 'budgets.dart';
import 'game_config.dart';
import 'game_models.dart';
import 'game_persistence.dart';
import 'systems/damage_system.dart';
import 'weapons/weapon_context.dart';
import 'weapons/weapon_system.dart';
import 'windows_audio_stub.dart'
    if (dart.library.io) 'windows_audio_ffi.dart'
    as windows_audio;

part 'arcane_game_effects.dart';
part 'arcane_game_lifecycle.dart';
part 'arcane_game_systems.dart';
part 'arcane_game_qa.dart';

/// Core Flame game driving Arcane Sword & Sorcery V1.
class ArcaneGame extends FlameGame with ChangeNotifier, KeyboardEvents {
  ArcaneGame({
    this.onStateChanged,
    AudioService? audioService,
    SaveRepository? saveRepository,
    Random? random,
  }) : _audio =
           audioService ??
           windows_audio.createWindowsAudioService() ??
           FlameAudioService(),
       _saveRepository = saveRepository ?? SharedPrefsSaveRepository(),
       _random = random ?? Random(),
       super(
         camera: CameraComponent.withFixedResolution(width: 1920, height: 1080),
       );

  static const arenaSize = Size(5760, 3240);
  static const arenaCenter = Offset(2880, 1620);

  final void Function(HudState state)? onStateChanged;
  final AudioService _audio;
  final SaveRepository _saveRepository;
  final Random _random;
  final WeaponSystem weaponSystem = WeaponSystem();
  final DamageSystem damage = DamageSystem();
  late final WeaponContext weaponContext = WeaponContext(this);

  late PlayerComponent player;
  final List<EnemyComponent> enemies = [];
  final Map<(int, int), List<EnemyComponent>> _enemyGrid = {};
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
  final Map<String, Sprite> enemySprites = {};
  final Map<String, List<Sprite>> enemyFrames = {};
  final Map<String, List<Sprite>> bossFrames = {};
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
  bool endlessUnlocked = false;
  SaveData _saveData = SaveData.defaultData;

  // Run state
  bool running = false;
  bool won = false;
  bool endlessMode = false;
  bool practiceRun = false;
  bool qaInvulnerable = false;
  bool qaFastForward = false;
  int goldEarned = 0;
  int bossesDefeated = 0;
  final List<String> relicsHeld = [];
  String className = GameConfig.defaultClassName;
  String arenaName = GameConfig.defaultArenaName;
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
  double playerHealth = playerBaseStats.maxHealth;
  double playerMaxHealth = playerBaseStats.maxHealth;
  double moveSpeed = playerBaseStats.moveSpeed;
  double xpPickupRadius = playerBaseStats.xpPickupRadius;
  double healthRegen = playerBaseStats.healthRegen;
  double damageReduction = playerBaseStats.damageReduction;
  double xpBonus = playerBaseStats.xpBonus;

  bool get hasMagic => weaponSystem.has(magicWeapon.id);
  set hasMagic(bool value) => _setDiscoveredWeapon(magicWeapon.id, value);
  bool hasStrongerSword = false;
  bool hasBarrier = false;
  bool get hasInferno => weaponSystem.has(infernoWeapon.id);
  set hasInferno(bool value) => _setDiscoveredWeapon(infernoWeapon.id, value);

  double barrierHealth = playerBaseStats.barrierHealth;
  double barrierMaxHealth = playerBaseStats.barrierHealth;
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
  double _elapsedAccumulator = 0;
  double _breatherRemaining = 0;
  double _roundBannerRemaining = 0;
  double _bossEnrageRemaining = 0;
  EnemyComponent? _currentBoss;
  bool _bossRoundCleared = false;
  String? _discoveryBannerText;
  double _discoveryBannerTimer = 0;

  // Screen shake state
  double _shakeIntensity = 0;
  double _shakeDuration = 0;
  double _shakeTimer = 0;

  // UI sync throttle
  double _uiSyncAccumulator = 0;
  double _debugFrameTimeAverage = 0;
  double _debugSyncAccumulator = 0;
  bool _upgradeModalOpen = false;
  bool _updatingComponents = false;
  final List<ProjectileComponent> _pendingProjectileMounts = [];
  String? persistenceError;
  int _runSequence = 0;

  double get breatherRemaining => _breatherRemaining;
  EnemyComponent? get currentBoss => _currentBoss;
  int get activeEnemySlots => enemies.fold(
    0,
    (slots, enemy) =>
        slots +
        (enemy.active ? (enemy.isBoss ? GameBudgets.bossEnemySlots : 1) : 0),
  );
  int get enemySlotCap =>
      kIsWeb ? GameBudgets.webEnemies : GameBudgets.nativeEnemies;
  bool get pausedForUpgrade =>
      _upgradeModalOpen || overlays.isActive(GameOverlays.upgrade);

  void _setDiscoveredWeapon(String id, bool discovered) {
    if (!discovered) {
      weaponSystem.remove(id);
      return;
    }
    if (weaponSystem.has(id)) return;
    final weapon = weaponSystem.grant(id);
    if (weapon.definition.tags.contains('arcane')) {
      weapon.damageMultiplier *= pow(
        1.2,
        upgradeLevels['arcane'] ?? 0,
      ).toDouble();
      weapon.cooldownMultiplier *= pow(
        0.9,
        upgradeLevels['quick'] ?? 0,
      ).toDouble();
    }
    if (id == magicWeapon.id) {
      weapon.projectileBonus += upgradeLevels['twin'] ?? 0;
    }
  }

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
      final key = (cellX, cellY);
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
        final bucket = _enemyGrid[(x, y)];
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
      debugVisible: overlays.isActive(GameOverlays.debug),
      practiceRun: practiceRun,
      qaInvulnerable: qaInvulnerable,
      qaFastForward: qaFastForward,
      fps: _debugFrameTimeAverage > 0 ? 1 / _debugFrameTimeAverage : 0,
      activeEnemyCount: enemies.where((enemy) => enemy.active).length,
      activeProjectileCount: projectiles
          .where((projectile) => projectile.active)
          .length,
      activeGemCount: gems.where((gem) => !gem.isRemoved).length,
      floatingTextCount: world.children
          .query<FloatingTextComponent>()
          .where((text) => !text.isRemoved)
          .length,
      isBossRound: GameConfig.isBossRound(round),
      bossName: _currentBoss?.bossName,
      bossHealth: _currentBoss?.health ?? 0,
      bossMaxHealth: _currentBoss?.maxHealth ?? 0,
      bossEnraged: _currentBoss?.bossEnraged ?? false,
      bossEnrageRemaining: _bossEnrageRemaining,
      endlessMode: endlessMode,
      endlessUnlocked: endlessUnlocked,
      goldEarned: goldEarned,
      bossesDefeated: bossesDefeated,
      relicsHeld: List.unmodifiable(relicsHeld),
      className: className,
      arenaName: arenaName,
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

    _applySaveData(
      await _saveRepository.load(defaultTouchControls: _defaultTouchControls()),
    );
    _emitState();
  }

  void _applySaveData(SaveData data) {
    _saveData = data;
    highScore = data.highScore;
    bestKills = data.bestKills;
    bestTimeSeconds = data.bestTimeSeconds;
    masterVolume = data.masterVolume;
    touchControlsEnabled = data.touchControlsEnabled;
    endlessUnlocked = data.endlessUnlocked;
  }

  @override
  void onRemove() {
    unawaited(_audio.dispose());
    super.onRemove();
  }

  Future<void> _loadSprites() async {
    final loads = <Future<void>>[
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
    ];
    for (final definition in enemyDefinitions) {
      loads
        ..add(
          Sprite.load(definition.fallbackSprite)
              .then((sprite) => enemySprites[definition.id] = sprite),
        )
        ..add(
          _loadSheetFrames(
            definition.sheet,
            definition.frameWidth.toDouble(),
            definition.frameHeight.toDouble(),
            definition.frameCount,
          ).then((frames) => enemyFrames[definition.id] = frames),
        );
    }
    for (final definition in bossDefinitions) {
      final frameSize = definition.spriteTier.sourcePixels.toDouble();
      loads.add(
        _loadSheetFrames(
          definition.spriteSheet,
          frameSize,
          frameSize,
          definition.frameCount,
        ).then((frames) => bossFrames[definition.id] = frames),
      );
    }
    await Future.wait(loads);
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
      if (event.logicalKey == LogicalKeyboardKey.f3) {
        if (overlays.isActive(GameOverlays.debug)) {
          overlays.remove(GameOverlays.debug);
        } else {
          _showOverlay(GameOverlays.debug);
        }
        _emitState();
        return KeyEventResult.handled;
      }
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
    if (dt > 0) {
      _debugFrameTimeAverage = _debugFrameTimeAverage == 0
          ? dt
          : _debugFrameTimeAverage * 0.9 + dt * 0.1;
    }
    final gameDt = qaFastForward ? dt * 3 : dt;
    if (running) _rebuildEnemyGrid();
    _updatingComponents = true;
    try {
      super.update(gameDt);
    } finally {
      _updatingComponents = false;
    }
    for (final projectile in _pendingProjectileMounts) {
      world.add(projectile);
    }
    _pendingProjectileMounts.clear();
    _removeExpiredFloatingTexts();
    if (!running) {
      if (overlays.isActive(GameOverlays.debug)) {
        _debugSyncAccumulator += dt;
        if (_debugSyncAccumulator >= 0.1) {
          _debugSyncAccumulator = 0;
          _emitState();
        }
      }
      return;
    }

    animClock += gameDt;

    if (_roundBannerRemaining > 0) {
      _roundBannerRemaining -= gameDt;
      if (_roundBannerRemaining <= 0) {
        _roundBannerRemaining = 0;
        _hideOverlay(GameOverlays.roundBanner);
      }
    }

    if (_discoveryBannerTimer > 0) {
      _discoveryBannerTimer -= gameDt;
      if (_discoveryBannerTimer <= 0) {
        _discoveryBannerTimer = 0;
        _discoveryBannerText = null;
      }
    }

    // Round progression & breather handling
    if (_breatherRemaining > 0) {
      _breatherRemaining = max(0, _breatherRemaining - gameDt);
    } else {
      _elapsedAccumulator += gameDt;
      while (_elapsedAccumulator >= 1.0) {
        _elapsedAccumulator -= 1.0;
        elapsedSeconds++;
        elapsedMinutes = elapsedSeconds ~/ 60;
      }

      if (GameConfig.isBossRound(round)) {
        final boss = _currentBoss;
        if (boss == null) {
          _trySpawnBoss();
        } else if (!boss.bossEnraged) {
          _bossEnrageRemaining = max(0, _bossEnrageRemaining - gameDt);
          if (_bossEnrageRemaining == 0) boss.enrage();
        }
      } else {
        _roundAccumulator += gameDt;
        if (_roundAccumulator >= GameConfig.roundDurationSeconds) {
          _advanceRound();
        }
      }

      // Enemy spawner (pauses during breather and when alive cap is reached)
      if (_breatherRemaining <= 0) {
        _spawnAccumulator += gameDt;
        final spawnRate =
            (GameConfig.baseSpawnRate +
                (round - 1) * GameConfig.spawnRatePerRound) *
            (GameConfig.isBossRound(round)
                ? GameConfig.bossSpawnRateMultiplier
                : 1);
        final spawnInterval = 1.0 / spawnRate;
        var spawnedThisFrame = 0;
        while (_spawnAccumulator >= spawnInterval &&
            spawnedThisFrame < GameConfig.maxSpawnsPerFrame) {
          _spawnAccumulator -= spawnInterval;
          _trySpawnEnemy();
          spawnedThisFrame++;
        }
      }
    }
    roundTimeRemaining = GameConfig.isBossRound(round)
        ? (_currentBoss == null
              ? GameConfig.bossEnrageSeconds.ceil()
              : _bossEnrageRemaining.ceil())
        : (GameConfig.roundDurationSeconds - _roundAccumulator).ceil();

    playerHealth = min(playerMaxHealth, playerHealth + healthRegen * gameDt);

    final movementKeys = HardwareKeyboard.instance.logicalKeysPressed;
    player.updateMovement(movementKeys, joystickInput, moveSpeed, gameDt);
    weaponSystem.update(weaponContext, gameDt);
    _updateBarrier(gameDt);
    _updateTouchDamage();
    _collectGems(gameDt);
    _checkDiscoveries();
    _relocateFarEnemies();
    _updateCamera(gameDt);

    _uiSyncAccumulator += dt;
    if (_uiSyncAccumulator >= 0.08) {
      _uiSyncAccumulator = 0;
      _emitState();
    }
  }

  void _removeExpiredFloatingTexts() {
    final expired = world.children
        .query<FloatingTextComponent>()
        .where((text) => text.isExpired)
        .toList();
    for (final text in expired) {
      text.removeFromParent();
    }
  }

  void _trySpawnBoss() {
    if (_currentBoss != null || _bossRoundCleared) return;
    if (activeEnemySlots + GameBudgets.bossEnemySlots > enemySlotCap) return;
    EnemyComponent? available;
    for (final enemy in enemies) {
      if (!enemy.active) {
        available = enemy;
        break;
      }
    }
    if (available == null) return;

    final definition = bossDefinitionForRound(round);
    available.activate(
      id: definition.enemyId,
      bossDefinition: definition,
      spawnPosition: _randomPositionAroundPlayer(),
      round: round,
    );
    _currentBoss = available;
    _bossEnrageRemaining = GameConfig.bossEnrageSeconds;
  }

  void bossDefeated(EnemyComponent boss) {
    if (!identical(_currentBoss, boss)) return;
    _currentBoss = null;
    _bossRoundCleared = true;
    bossesDefeated++;
    if (!endlessMode && round == GameConfig.maxRounds) {
      if (!practiceRun) endlessUnlocked = true;
      winRun();
      return;
    }
    _advanceRound();
  }

  void _advanceRound() {
    round++;
    _roundAccumulator = 0;
    _spawnAccumulator = 0;
    _breatherRemaining = GameConfig.nextRoundBreather(_random);
    _roundBannerRemaining = GameConfig.roundBannerSeconds;
    _bossRoundCleared = false;
    _bossEnrageRemaining = 0;
    roundTimeRemaining = GameConfig.isBossRound(round)
        ? GameConfig.bossEnrageSeconds.ceil()
        : GameConfig.roundDurationSeconds;
    _showOverlay(GameOverlays.roundBanner);
    playSfx(GameSfx.roundStart);
    _emitState();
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
