part of 'arcane_game.dart';

extension ArcaneGameLifecycle on ArcaneGame {
  /// Starts a fresh run from the center of the arena.
  void startRun({bool endless = false}) {
    if (endless && !endlessUnlocked) {
      throw StateError('Endless mode is not unlocked yet.');
    }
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
    endlessMode = endless;
    goldEarned = 0;
    bossesDefeated = 0;
    relicsHeld.clear();
    className = GameConfig.defaultClassName;
    arenaName = GameConfig.defaultArenaName;
    _currentBoss = null;
    _bossEnrageRemaining = 0;
    _bossRoundCleared = false;
    elapsedSeconds = 0;
    elapsedMinutes = 0;
    kills = 0;
    level = 1;
    xp = 0;
    xpForNextLevel = GameConfig.initialXpRequirement;
    pendingLevelUps = 0;
    playerMaxHealth = playerBaseStats.maxHealth;
    playerHealth = playerBaseStats.maxHealth;
    moveSpeed = playerBaseStats.moveSpeed;
    xpPickupRadius = playerBaseStats.xpPickupRadius;
    healthRegen = playerBaseStats.healthRegen;
    damageReduction = playerBaseStats.damageReduction;
    xpBonus = playerBaseStats.xpBonus;
    swordDamage = playerBaseStats.sword.damage;
    swordCooldown = playerBaseStats.sword.cooldown;
    swordReach = playerBaseStats.sword.reach;
    magicDamage = playerBaseStats.magic.damage;
    magicCooldown = playerBaseStats.magic.cooldown;
    magicProjectiles = playerBaseStats.magic.projectiles;
    hasMagic = false;
    hasStrongerSword = false;
    hasBarrier = false;
    hasInferno = false;
    infernoDamage = playerBaseStats.inferno.damage;
    infernoCooldown = playerBaseStats.inferno.cooldown;
    barrierHealth = playerBaseStats.barrierHealth;
    barrierMaxHealth = playerBaseStats.barrierHealth;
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
    final cap = kIsWeb ? GameBudgets.webEnemies : GameBudgets.nativeEnemies;
    for (var i = 0; i < cap; i++) {
      final enemy = EnemyComponent()..poolIndex = i;
      enemies.add(enemy);
      world.add(enemy);
    }
  }

  void _spawnDiscoveries() {
    for (var i = 0; i < discoveryDefinitions.length; i++) {
      final definition = discoveryDefinitions[i];
      final discovery = DiscoveryComponent(
        position: Vector2(definition.position.dx, definition.position.dy),
        name: definition.name,
        type: definition.type,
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
    final next = _saveData.copyWith(
      masterVolume: masterVolume,
      touchControlsEnabled: touchControlsEnabled,
      endlessUnlocked: endlessUnlocked,
    );
    await _saveRepository.save(next);
    _applySaveData(next);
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
      final next = _saveData.copyWith(
        highScore: max(highScore, runScore),
        bestKills: max(bestKills, kills),
        bestTimeSeconds: max(bestTimeSeconds, elapsedSeconds),
        endlessUnlocked: endlessUnlocked,
      );
      if (next.highScore == highScore &&
          next.bestKills == bestKills &&
          next.bestTimeSeconds == bestTimeSeconds &&
          next.endlessUnlocked == _saveData.endlessUnlocked) {
        return;
      }
      await _saveRepository.save(next);
      if (runSequence != _runSequence) return;
      _applySaveData(next);
      _emitState();
    } on PlatformException catch (error, stackTrace) {
      _reportScoreSaveFailure(error, stackTrace, runSequence);
    } on MissingPluginException catch (error, stackTrace) {
      _reportScoreSaveFailure(error, stackTrace, runSequence);
    } on SaveWriteException catch (error, stackTrace) {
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
