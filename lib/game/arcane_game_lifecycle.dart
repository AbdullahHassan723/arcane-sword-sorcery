part of 'arcane_game.dart';

extension ArcaneGameLifecycle on ArcaneGame {
  /// Starts a fresh 10-round run from the center of the arena.
  void startRun() {
    _runSequence++;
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
    roundTimeRemaining = GameConfig.roundDurationSeconds;
    elapsedSeconds = 0;
    elapsedMinutes = 0;
    kills = 0;
    level = 1;
    xp = 0;
    xpForNextLevel = GameConfig.initialXpRequirement;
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
    _roundBannerRemaining = GameConfig.roundBannerSeconds;
    _discoveryBannerText = null;
    _discoveryBannerTimer = 0;
    persistenceError = null;
    _magicCasting = false;
    _magicCastTimer = 0;
    _infernoCasting = false;
    _infernoCastTimer = 0;
    _shakeTimer = 0;
    _shakeIntensity = 0;

    player = PlayerComponent()
      ..position = Vector2(ArcaneGame.arenaCenter.dx, ArcaneGame.arenaCenter.dy)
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
    final cap = kIsWeb ? GameConfig.webEnemyPoolSize : GameConfig.enemyPoolSize;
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

  /// Pauses an active run when the window or app loses focus (e.g. Alt-Tab).
  void pauseOnFocusLoss() {
    joystickInput.setZero();
    if (!running || paused || pausedForUpgrade) return;
    pauseEngine();
    _showOverlay(GameOverlays.pause);
    _emitState();
  }

  void endRun() => _finishRun(didWin: false);

  void winRun() => _finishRun(didWin: true);

  Future<void> saveSettings() async {
    final saved = await _persistence.saveSettings(
      masterVolume: masterVolume,
      touchControlsEnabled: touchControlsEnabled,
    );
    if (!saved) throw const GamePersistenceWriteException();
  }

  void _finishRun({required bool didWin}) {
    if (!running) return;
    running = false;
    won = didWin;
    _upgradeModalOpen = false;
    persistenceError = null;
    unawaited(_saveScore(_runSequence));
    pauseEngine();
    _hideOverlay(GameOverlays.hud);
    _hideOverlay(GameOverlays.pause);
    _hideOverlay(GameOverlays.upgrade);
    _hideOverlay(GameOverlays.roundBanner);
    _showOverlay(GameOverlays.gameOver);
    _emitState();
  }

  Future<void> _saveScore(int runSequence) async {
    try {
      final runScore = computeRunScore(kills, elapsedSeconds, level);
      final runKills = kills;
      final runTimeSeconds = elapsedSeconds;
      var changed = false;
      if (runScore > highScore) {
        if (!await _persistence.saveBestRecord(
          BestRecord.highScore,
          runScore,
        )) {
          throw const GamePersistenceWriteException();
        }
        highScore = runScore;
        changed = true;
      }
      if (runKills > bestKills) {
        if (!await _persistence.saveBestRecord(BestRecord.kills, runKills)) {
          throw const GamePersistenceWriteException();
        }
        bestKills = runKills;
        changed = true;
      }
      if (runTimeSeconds > bestTimeSeconds) {
        if (!await _persistence.saveBestRecord(
          BestRecord.timeSeconds,
          runTimeSeconds,
        )) {
          throw const GamePersistenceWriteException();
        }
        bestTimeSeconds = elapsedSeconds;
        changed = true;
      }
      if (changed) _emitState();
    } on PlatformException catch (error, stackTrace) {
      _reportScoreSaveFailure(error, stackTrace, runSequence);
    } on MissingPluginException catch (error, stackTrace) {
      _reportScoreSaveFailure(error, stackTrace, runSequence);
    } on GamePersistenceWriteException catch (error, stackTrace) {
      _reportScoreSaveFailure(error, stackTrace, runSequence);
    }
  }

  void _reportScoreSaveFailure(
    Object error,
    StackTrace stackTrace,
    int runSequence,
  ) {
    debugPrint('Could not save run records: $error\n$stackTrace');
    if (runSequence != _runSequence) return;
    persistenceError =
        'Could not save run records. Your latest score may not be retained.';
    _emitState();
  }
}
