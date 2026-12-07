import 'dart:async';
import 'dart:math';

import 'package:flame/components.dart';
import 'package:flame/events.dart';
import 'package:flame/game.dart';
import 'package:flame/sprite.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, KeyEventResult;
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'arcane_components.dart';
import 'audio_service.dart';
import 'game_models.dart';
import 'windows_audio_stub.dart'
    if (dart.library.io) 'windows_audio_ffi.dart'
    as windows_audio;

/// Core Flame game driving Arcane Sword & Sorcery V1.
class ArcaneGame extends FlameGame with ChangeNotifier, KeyboardEvents {
  ArcaneGame({this.onStateChanged, AudioService? audioService, Random? random})
    : _audio =
          audioService ??
          windows_audio.createWindowsAudioService() ??
          FlameAudioService(),
      _random = random ?? Random(),
      super(
        camera: CameraComponent.withFixedResolution(width: 1920, height: 1080),
      );

  static const arenaSize = Size(5760, 3240);
  static const arenaCenter = Offset(2880, 1620);

  final void Function(HudState state)? onStateChanged;
  final AudioService _audio;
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
  int roundTimeRemaining = 75;
  int elapsedSeconds = 0;
  int elapsedMinutes = 0;
  int kills = 0;
  int level = 1;
  int xp = 0;
  int xpForNextLevel = 10;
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

  void addFloatingText(
    Vector2 position,
    String text,
    Color color, {
    double fontSize = 22,
    double duration = 0.7,
    bool isDamageNumber = false,
  }) {
    _damageTexts.removeWhere((floatingText) => floatingText.isRemoved);
    if (isDamageNumber && _damageTexts.length >= 40) {
      _damageTexts.removeAt(0).removeFromParent();
    }

    final floatingText = FloatingTextComponent(
      position: position + Vector2(0, -30),
      text: text,
      color: color,
      fontSize: fontSize,
      duration: duration,
      isDamageNumber: isDamageNumber,
    );
    if (isDamageNumber) _damageTexts.add(floatingText);
    world.add(floatingText);
  }

  void spawnXpGem(Vector2 position, int value) {
    final gem = XpGemComponent(position: position, value: value);
    gems.add(gem);
    world.add(gem);
    if (gems.length > 300) _mergeNearbyXpGems();
  }

  ProjectileComponent spawnProjectile({
    required ProjectileType type,
    required Vector2 start,
    required Vector2 direction,
    Vector2? target,
    double damage = 0,
  }) {
    ProjectileComponent? projectile;
    for (final pooled in _projectilePool) {
      if (!pooled.active && pooled.type == type) {
        projectile = pooled;
        break;
      }
    }

    if (projectile == null) {
      projectile = switch (type) {
        ProjectileType.magic => ProjectileComponent.magic(
          start: Vector2.zero(),
          direction: Vector2.zero(),
        ),
        ProjectileType.inferno => ProjectileComponent.inferno(
          start: Vector2.zero(),
          direction: Vector2.zero(),
          target: Vector2.zero(),
        ),
        ProjectileType.enemy => ProjectileComponent.enemy(
          start: Vector2.zero(),
          direction: Vector2.zero(),
          damage: 0,
        ),
      };
      _projectilePool.add(projectile);
      world.add(projectile);
    }

    projectile.activate(
      start: start,
      direction: direction,
      target: target,
      damage: damage,
    );
    projectiles.add(projectile);
    return projectile;
  }

  void releaseProjectile(ProjectileComponent projectile) {
    projectile.deactivate();
    projectiles.remove(projectile);
  }

  ImpactBurstComponent spawnImpactBurst(Vector2 position) {
    final effect = _takeImpactBurst();
    effect.activate(position);
    return effect;
  }

  ImpactBurstComponent _takeImpactBurst() {
    for (final effect in _impactBurstPool) {
      if (!effect.active) return effect;
    }
    final effect = ImpactBurstComponent();
    _impactBurstPool.add(effect);
    world.add(effect);
    return effect;
  }

  InfernoExplosionComponent spawnInfernoExplosion(Vector2 position) {
    InfernoExplosionComponent? effect;
    for (final pooled in _infernoExplosionPool) {
      if (!pooled.active) {
        effect = pooled;
        break;
      }
    }
    if (effect == null) {
      effect = InfernoExplosionComponent();
      _infernoExplosionPool.add(effect);
      world.add(effect);
    }
    effect.activate(position);
    return effect;
  }

  ScorchMarkComponent spawnScorchMark(Vector2 position) {
    ScorchMarkComponent? effect;
    for (final pooled in _scorchMarkPool) {
      if (!pooled.active) {
        effect = pooled;
        break;
      }
    }
    if (effect == null) {
      effect = ScorchMarkComponent();
      _scorchMarkPool.add(effect);
      world.add(effect);
    }
    effect.activate(position);
    return effect;
  }

  void releaseImpactBurst(ImpactBurstComponent effect) => effect.deactivate();

  void releaseInfernoExplosion(InfernoExplosionComponent effect) =>
      effect.deactivate();

  void releaseScorchMark(ScorchMarkComponent effect) => effect.deactivate();

  void _mergeNearbyXpGems() {
    const cellSize = 96.0;
    const mergeDistanceSquared = cellSize * cellSize;
    final buckets = <(int, int), List<XpGemComponent>>{};
    var writeIndex = 0;

    for (var i = 0; i < gems.length; i++) {
      final gem = gems[i];
      if (gem.isRemoved) continue;

      final cellX = (gem.position.x / cellSize).floor();
      final cellY = (gem.position.y / cellSize).floor();
      XpGemComponent? nearbyGem;
      for (var x = cellX - 1; x <= cellX + 1; x++) {
        for (var y = cellY - 1; y <= cellY + 1; y++) {
          for (final candidate in buckets[(x, y)] ?? const []) {
            if (candidate.position.distanceToSquared(gem.position) <=
                mergeDistanceSquared) {
              nearbyGem = candidate;
              break;
            }
          }
          if (nearbyGem != null) break;
        }
        if (nearbyGem != null) break;
      }

      if (nearbyGem != null) {
        nearbyGem.merge(gem);
        gem.removeFromParent();
      } else {
        gems[writeIndex++] = gem;
        buckets.putIfAbsent((cellX, cellY), () => []).add(gem);
      }
    }

    gems.length = writeIndex;
  }

  void damageBarrier(double amount) {
    if (!hasBarrier || barrierBroken) return;
    barrierHealth -= amount;
    barrierHitFlash = 0.1;
    if (barrierHealth <= 0) {
      barrierHealth = 0;
      barrierBroken = true;
      barrierRespawnTimer = 5.0;
      barrierShatterTimer = 0.3;
      playSfx(GameSfx.barrierShatter);
    }
  }

  @override
  Color backgroundColor() => const Color(0xFF161C18);

  @override
  Future<void> onLoad() async {
    camera.viewfinder.zoom = 1;
    await _loadSprites();
    await _audio.init();

    final prefs = await SharedPreferences.getInstance();
    highScore = prefs.getInt('high_score') ?? 0;
    bestKills = prefs.getInt('best_kills') ?? 0;
    bestTimeSeconds = prefs.getInt('best_time_seconds') ?? 0;
    masterVolume = prefs.getDouble('master_volume') ?? 1.0;
    touchControlsEnabled =
        prefs.getBool('touch_controls_enabled') ?? _defaultTouchControls();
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

  /// Starts a fresh 10-round run from the center of the arena.
  void startRun() {
    for (final enemy in enemies) {
      enemy.deactivate();
    }
    for (final projectile in projectiles) {
      projectile.deactivate();
    }
    projectiles.clear();
    for (final effect in _impactBurstPool) {
      effect.deactivate();
    }
    for (final effect in _infernoExplosionPool) {
      effect.deactivate();
    }
    for (final effect in _scorchMarkPool) {
      effect.deactivate();
    }

    for (final component in <Component>[
      ...gems,
      ...discoveries,
      ...world.children.query<FloatingTextComponent>(),
    ]) {
      component.removeFromParent();
    }
    projectiles.clear();
    gems.clear();
    discoveries.clear();
    _damageTexts.clear();

    if (world.children.query<PlayerComponent>().isNotEmpty) {
      player.removeFromParent();
    }

    round = 1;
    roundTimeRemaining = 75;
    elapsedSeconds = 0;
    elapsedMinutes = 0;
    kills = 0;
    level = 1;
    xp = 0;
    xpForNextLevel = 10;
    pendingLevelUps = 0;
    playerMaxHealth = 100;
    playerHealth = 100;
    moveSpeed = 320;
    xpPickupRadius = 192;
    healthRegen = 0;
    damageReduction = 0;
    swordDamage = 10;
    swordCooldown = 1.0;
    swordReach = 96;
    magicDamage = 8;
    magicCooldown = 1.5;
    magicProjectiles = 1;
    hasMagic = false;
    hasStrongerSword = false;
    hasBarrier = false;
    hasInferno = false;
    infernoDamage = 18;
    barrierHealth = 60;
    barrierMaxHealth = 60;
    barrierBroken = false;
    barrierRespawnTimer = 0;
    barrierHitFlash = 0;
    barrierShatterTimer = 0;
    barrierRespawnAnimTimer = 0;
    upgradeLevels.clear();
    offeredUpgrades = [];
    running = true;
    won = false;
    joystickInput.setZero();

    _spawnAccumulator = 0;
    _roundAccumulator = 0;
    _magicAccumulator = 0;
    _infernoAccumulator = 0;
    _elapsedAccumulator = 0;
    _breatherRemaining = 0;
    _roundBannerRemaining = 2.5;
    _discoveryBannerText = null;
    _discoveryBannerTimer = 0;
    _magicCasting = false;
    _magicCastTimer = 0;
    _infernoCasting = false;
    _infernoCastTimer = 0;
    _shakeTimer = 0;
    _shakeIntensity = 0;

    player = PlayerComponent()
      ..position = Vector2(arenaCenter.dx, arenaCenter.dy)
      ..anchor = Anchor.center;
    world.add(player);
    camera.viewfinder.position = player.position.clone();
    _addArenaFloor();
    _initEnemyPool();
    _spawnDiscoveries();

    _hideOverlay(GameOverlays.menu);
    _hideOverlay(GameOverlays.gameOver);
    _hideOverlay(GameOverlays.pause);
    _hideOverlay(GameOverlays.upgrade);
    _hideOverlay(GameOverlays.settings);
    _upgradeModalOpen = false;
    _showOverlay(GameOverlays.hud);
    _showOverlay(GameOverlays.roundBanner);
    playSfx(GameSfx.roundStart);
    resumeEngine();
    _emitState();
  }

  void _addArenaFloor() {
    for (final component
        in world.children.query<ArenaFloorComponent>().toList()) {
      component.removeFromParent();
    }
    world.add(ArenaFloorComponent());
  }

  void _initEnemyPool() {
    if (enemies.isNotEmpty) return;
    final cap = kIsWeb ? 120 : 200;
    for (var i = 0; i < cap; i++) {
      final enemy = EnemyComponent()..poolIndex = i;
      enemies.add(enemy);
      world.add(enemy);
    }
  }

  void _spawnDiscoveries() {
    const specs = [
      (
        type: DiscoveryType.basicMagic,
        pos: Offset(3440, 1200), // 700 px NE from center
        name: 'Basic Magic',
      ),
      (
        type: DiscoveryType.strongerSword,
        pos: Offset(1760, 2460), // 1400 px SW from center
        name: 'Stronger Sword',
      ),
      (
        type: DiscoveryType.barrier,
        pos: Offset(4760, 480), // ~2199 px ENE from center
        name: 'Barrier',
      ),
      (
        type: DiscoveryType.infernoBurst,
        pos: Offset(280, 140), // ~2992 px near NW corner
        name: 'Inferno Burst',
      ),
    ];

    for (var i = 0; i < specs.length; i++) {
      final s = specs[i];
      final discovery = DiscoveryComponent(
        position: Vector2(s.pos.dx, s.pos.dy),
        name: s.name,
        type: s.type,
        index: i,
      );
      discoveries.add(discovery);
      world.add(discovery);
    }
  }

  void returnToMenu() {
    running = false;
    _upgradeModalOpen = false;
    pauseEngine();
    _hideOverlay(GameOverlays.hud);
    _hideOverlay(GameOverlays.gameOver);
    _hideOverlay(GameOverlays.pause);
    _hideOverlay(GameOverlays.upgrade);
    _hideOverlay(GameOverlays.roundBanner);
    _hideOverlay(GameOverlays.settings);
    _showOverlay(GameOverlays.menu);
    _emitState();
  }

  void togglePause() {
    if (!running) return;
    joystickInput.setZero();
    if (paused) {
      resumeEngine();
      _hideOverlay(GameOverlays.pause);
      _hideOverlay(GameOverlays.settings);
    } else {
      pauseEngine();
      _showOverlay(GameOverlays.pause);
    }
    _emitState();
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

  /// Pauses an active run when the window or app loses focus (e.g. Alt-Tab).
  void pauseOnFocusLoss() {
    joystickInput.setZero();
    if (!running || paused || pausedForUpgrade) return;
    pauseEngine();
    _showOverlay(GameOverlays.pause);
    _emitState();
  }

  void endRun() {
    if (!running) return;
    running = false;
    won = false;
    _upgradeModalOpen = false;
    _saveScore();
    pauseEngine();
    _hideOverlay(GameOverlays.hud);
    _hideOverlay(GameOverlays.pause);
    _hideOverlay(GameOverlays.upgrade);
    _hideOverlay(GameOverlays.roundBanner);
    _showOverlay(GameOverlays.gameOver);
    _emitState();
  }

  void winRun() {
    if (!running) return;
    running = false;
    won = true;
    _upgradeModalOpen = false;
    _saveScore();
    pauseEngine();
    _hideOverlay(GameOverlays.hud);
    _hideOverlay(GameOverlays.pause);
    _hideOverlay(GameOverlays.upgrade);
    _hideOverlay(GameOverlays.roundBanner);
    _showOverlay(GameOverlays.gameOver);
    _emitState();
  }

  Future<void> _saveScore() async {
    final prefs = await SharedPreferences.getInstance();
    final runScore = computeRunScore(kills, elapsedSeconds, level);
    var changed = false;
    if (runScore > highScore) {
      highScore = runScore;
      await prefs.setInt('high_score', highScore);
      changed = true;
    }
    if (kills > bestKills) {
      bestKills = kills;
      await prefs.setInt('best_kills', bestKills);
      changed = true;
    }
    if (elapsedSeconds > bestTimeSeconds) {
      bestTimeSeconds = elapsedSeconds;
      await prefs.setInt('best_time_seconds', bestTimeSeconds);
      changed = true;
    }
    if (changed) _emitState();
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
      if (_roundAccumulator >= 75.0) {
        _roundAccumulator -= 75.0;
        if (round >= 10) {
          winRun();
          return;
        }
        round++;
        _breatherRemaining = 3.0;
        _roundBannerRemaining = 2.5;
        _showOverlay(GameOverlays.roundBanner);
        playSfx(GameSfx.roundStart);
      }

      // Enemy spawner (pauses during breather and when alive cap is reached)
      _spawnAccumulator += dt;
      final spawnRate = 1.0 + (round - 1) * 0.25;
      final spawnInterval = 1.0 / spawnRate;
      var spawnedThisFrame = 0;
      while (_spawnAccumulator >= spawnInterval && spawnedThisFrame < 3) {
        _spawnAccumulator -= spawnInterval;
        _trySpawnEnemy();
        spawnedThisFrame++;
      }
    }
    roundTimeRemaining = (75 - _roundAccumulator).ceil();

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

  void _trySpawnEnemy() {
    EnemyComponent? slot;
    for (final enemy in enemies) {
      if (!enemy.active) {
        slot = enemy;
        break;
      }
    }
    if (slot == null) return; // Cap reached; do not queue skipped spawns.

    final roll = _random.nextDouble();
    final type = enemyTypeForSpawn(round, roll);

    final position = _randomPositionAroundPlayer();
    slot.activate(type: type, spawnPosition: position, round: round);
  }

  Vector2 _randomPositionAroundPlayer() {
    late Vector2 position;
    for (var attempt = 0; attempt < 12; attempt++) {
      final angle = _random.nextDouble() * pi * 2;
      final radius = 1120 + _random.nextDouble() * 160;
      position =
          player.position + Vector2(cos(angle) * radius, sin(angle) * radius);
      if (position.x >= 32 &&
          position.x <= arenaSize.width - 32 &&
          position.y >= 32 &&
          position.y <= arenaSize.height - 32) {
        return position;
      }
    }

    position.x = position.x.clamp(32, arenaSize.width - 32);
    position.y = position.y.clamp(32, arenaSize.height - 32);
    return position;
  }

  void _updateMagic(double dt) {
    if (!hasMagic) return;

    if (_magicCasting) {
      _magicCastTimer -= dt;
      if (_magicCastTimer <= 0) {
        _magicCasting = false;
        _fireMagicBolts();
      }
      return;
    }

    _magicAccumulator += dt;
    if (_magicAccumulator < magicCooldown) return;

    final hasTarget = enemies.any(
      (e) => e.active && e.position.distanceTo(player.position) <= 480,
    );
    if (!hasTarget) return;

    // 0.1 s hand glow before release
    _magicAccumulator = 0;
    _magicCasting = true;
    _magicCastTimer = 0.1;
    player.magicGlowTimer = 0.2;
  }

  void _fireMagicBolts() {
    final targets =
        enemies
            .where(
              (e) => e.active && e.position.distanceTo(player.position) <= 480,
            )
            .toList()
          ..sort(
            (a, b) => a.position
                .distanceTo(player.position)
                .compareTo(b.position.distanceTo(player.position)),
          );
    if (targets.isEmpty) return;

    final targetAngles = targets
        .map((t) => angleBetween(player.position, t.position))
        .toList();
    final launchAngles = computeTwinBoltAngles(targetAngles, magicProjectiles);

    playSfx(GameSfx.magicCast);
    for (final angle in launchAngles) {
      final direction = Vector2(cos(angle), sin(angle));
      spawnProjectile(
        type: ProjectileType.magic,
        start: player.position + direction * 24,
        direction: direction,
      );
    }
  }

  void _updateInferno(double dt) {
    if (!hasInferno) return;

    if (_infernoCasting) {
      _infernoCastTimer -= dt;
      if (_infernoCastTimer <= 0) {
        _infernoCasting = false;
        _fireInfernoBolt();
      }
      return;
    }

    _infernoAccumulator += dt;
    if (_infernoAccumulator < infernoCooldown) return;

    final hasTarget = enemies.any(
      (e) => e.active && e.position.distanceTo(player.position) <= 480,
    );
    if (!hasTarget) return;

    // 0.2 s flame gathering in hand before release
    _infernoAccumulator = 0;
    _infernoCasting = true;
    _infernoCastTimer = 0.2;
    player.infernoGlowTimer = 0.3;
    playSfx(GameSfx.infernoCast);
  }

  void _fireInfernoBolt() {
    const targetRangeSquared = 480 * 480;
    const neighborRangeSquared = 120 * 120;
    EnemyComponent? target;
    var targetNeighborCount = -1;
    var targetDistanceSquared = double.infinity;

    for (final candidate in enemies) {
      if (!candidate.active) continue;
      final distanceSquared = candidate.position.distanceToSquared(
        player.position,
      );
      if (distanceSquared > targetRangeSquared) continue;

      var neighborCount = 0;
      for (final enemy in enemies) {
        if (enemy.active &&
            enemy.position.distanceToSquared(candidate.position) <=
                neighborRangeSquared) {
          neighborCount++;
        }
      }

      if (neighborCount > targetNeighborCount ||
          (neighborCount == targetNeighborCount &&
              distanceSquared < targetDistanceSquared)) {
        target = candidate;
        targetNeighborCount = neighborCount;
        targetDistanceSquared = distanceSquared;
      }
    }

    if (target == null) return;
    final angle = angleBetween(player.position, target.position);
    final direction = Vector2(cos(angle), sin(angle));
    spawnProjectile(
      type: ProjectileType.inferno,
      start: player.position + direction * 30,
      direction: direction,
      target: target.position.clone(),
    );
  }

  void _updateBarrier(double dt) {
    if (!hasBarrier) return;
    barrierHitFlash = max(0, barrierHitFlash - dt);
    barrierShatterTimer = max(0, barrierShatterTimer - dt);
    barrierRespawnAnimTimer = max(0, barrierRespawnAnimTimer - dt);

    if (barrierBroken) {
      barrierRespawnTimer -= dt;
      if (barrierRespawnTimer <= 0) {
        barrierBroken = false;
        barrierHealth = barrierMaxHealth;
        barrierRespawnTimer = 0;
        barrierRespawnAnimTimer = 0.3;
        playSfx(GameSfx.barrierRespawn);

        // Push enemies inside radius just beyond edge without dealing damage
        for (final enemy in enemies) {
          if (!enemy.active) continue;
          final offset = enemy.position - player.position;
          final minDist = 160 + enemy.hitRadius + 8;
          if (offset.length < minDist) {
            final push = offset.length2 > 0
                ? offset.normalized()
                : Vector2(1, 0);
            enemy.position = player.position + push * minDist;
            enemy.position.x = enemy.position.x.clamp(24, arenaSize.width - 24);
            enemy.position.y = enemy.position.y.clamp(
              24,
              arenaSize.height - 24,
            );
          }
        }
      }
    }
  }

  void _updateTouchDamage() {
    for (final enemy in enemies) {
      if (!enemy.active) continue;
      final distance = enemy.position.distanceTo(player.position);
      if (hasBarrier && !barrierBroken && distance <= 160 + enemy.hitRadius) {
        final offset = enemy.position - player.position;
        final push = offset.length2 > 0 ? offset.normalized() : Vector2(1, 0);
        enemy.position = player.position + push * (160 + enemy.hitRadius);
        enemy.tryTouchBarrier();
      } else {
        enemy.tryTouchPlayer();
      }
    }
  }

  void _collectGems(double dt) {
    var index = 0;
    while (index < gems.length) {
      final gem = gems[index];
      if (gem.isRemoved) {
        gems.removeAt(index);
        continue;
      }
      var distance = gem.position.distanceTo(player.position);
      if (distance <= xpPickupRadius) {
        final direction = player.position - gem.position;
        if (direction.length2 > 0) {
          gem.position +=
              direction.normalized() * min(direction.length, 640 * dt);
        }
        distance = gem.position.distanceTo(player.position);
      }
      if (distance <= 42) {
        final gained = (gem.value * (1 + (upgradeLevels['scholar'] ?? 0) * 0.1))
            .round();
        addXp(gained);
        playSfx(GameSfx.xpPickup);
        gem.removeFromParent();
        gems.removeAt(index);
        continue;
      }
      index++;
    }
  }

  /// Grants [amount] XP, advancing levels and queueing upgrade choices.
  void addXp(int amount) {
    xp += amount;
    while (xp >= xpForNextLevel) {
      xp -= xpForNextLevel;
      level++;
      xpForNextLevel = xpRequiredForNextLevel(xpForNextLevel);
      pendingLevelUps++;
    }
    if (pendingLevelUps > 0 && running && !pausedForUpgrade) {
      openLevelUp();
    }
  }

  void openLevelUp() {
    if (!running || pendingLevelUps <= 0) return;

    final available = upgradePool.where((upgrade) {
      final current = upgradeLevels[upgrade.id] ?? 0;
      if (current >= upgrade.maxLevel) return false;
      if (upgrade.id == 'arcane' ||
          upgrade.id == 'quick' ||
          upgrade.id == 'twin') {
        return hasMagic;
      }
      return true;
    }).toList()..shuffle(_random);

    offeredUpgrades = available.take(3).toList();
    if (offeredUpgrades.isEmpty) {
      // All upgrades maxed: grant a crisp heal bonus instead of softlocking.
      pendingLevelUps = 0;
      playerHealth = min(playerMaxHealth, playerHealth + 25);
      addFloatingText(
        player.position,
        'MAX POWER! +25 HP',
        const Color(0xFFF4D35E),
      );
      _emitState();
      return;
    }

    playSfx(GameSfx.levelUp);
    _upgradeModalOpen = true;
    pauseEngine();
    _showOverlay(GameOverlays.upgrade);
    _emitState();
  }

  void chooseUpgrade(Upgrade upgrade) {
    upgradeLevels[upgrade.id] = (upgradeLevels[upgrade.id] ?? 0) + 1;
    switch (upgrade.id) {
      case 'keen':
        swordDamage *= 1.2;
      case 'swift':
        swordCooldown *= 0.9;
      case 'reach':
        swordReach *= 1.15;
      case 'arcane':
        magicDamage *= 1.2;
      case 'quick':
        magicCooldown *= 0.9;
      case 'twin':
        magicProjectiles++;
      case 'vitality':
        playerMaxHealth += 20;
        playerHealth = min(playerMaxHealth, playerHealth + 20);
      case 'fleet':
        moveSpeed *= 1.08;
      case 'recovery':
        healthRegen += 0.5;
      case 'iron':
        damageReduction = min(0.75, damageReduction + 0.05);
      case 'magnet':
        xpPickupRadius *= 1.25;
      case 'scholar':
        break;
    }

    pendingLevelUps = max(0, pendingLevelUps - 1);
    _upgradeModalOpen = false;
    _hideOverlay(GameOverlays.upgrade);
    if (pendingLevelUps > 0) {
      openLevelUp();
    } else {
      resumeEngine();
    }
    _emitState();
  }

  void _checkDiscoveries() {
    for (final discovery in discoveries.toList()) {
      if (discovery.isRemoved) continue;
      if (discovery.position.distanceTo(player.position) <= 72) {
        switch (discovery.type) {
          case DiscoveryType.basicMagic:
            hasMagic = true;
            _discoveryBannerText = 'DISCOVERED: BASIC MAGIC!';
          case DiscoveryType.strongerSword:
            hasStrongerSword = true;
            swordDamage *= 1.5;
            swordReach *= 1.15;
            swordCooldown *= 0.9;
            _discoveryBannerText = 'DISCOVERED: STRONGER SWORD!';
          case DiscoveryType.barrier:
            hasBarrier = true;
            barrierHealth = barrierMaxHealth;
            barrierBroken = false;
            _discoveryBannerText = 'DISCOVERED: ARCANE BARRIER!';
          case DiscoveryType.infernoBurst:
            hasInferno = true;
            _discoveryBannerText = 'DISCOVERED: INFERNO BURST!';
        }
        _discoveryBannerTimer = 2.8;
        playSfx(GameSfx.discovery);
        addFloatingText(
          discovery.position,
          discovery.name.toUpperCase(),
          const Color(0xFFF4D35E),
          fontSize: 26,
          duration: 1.2,
        );
        discovery.removeFromParent();
        discoveries.remove(discovery);
        _emitState();
      }
    }
  }

  void _relocateFarEnemies() {
    for (final enemy in enemies) {
      if (!enemy.active) continue;
      if (enemy.position.distanceTo(player.position) > 2000) {
        enemy.position.setFrom(_randomPositionAroundPlayer());
      }
    }
  }
}
