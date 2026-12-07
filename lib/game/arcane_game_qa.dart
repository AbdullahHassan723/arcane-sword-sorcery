part of 'arcane_game.dart';

extension ArcaneGameQa on ArcaneGame {
  void openQaTools() {
    _requireQaRun();
    practiceRun = true;
    if (overlays.registeredOverlays.contains(GameOverlays.qaTools)) {
      overlays.add(GameOverlays.qaTools);
    }
    _emitState();
  }

  void closeQaTools() {
    _hideOverlay(GameOverlays.qaTools);
    _emitState();
  }

  void setQaInvulnerable(bool enabled) {
    _requireQaRun();
    practiceRun = true;
    qaInvulnerable = enabled;
    _emitState();
  }

  void setQaFastForward(bool enabled) {
    _requireQaRun();
    practiceRun = true;
    qaFastForward = enabled;
    _emitState();
  }

  void qaHeal() {
    _requireQaRun();
    practiceRun = true;
    playerHealth = playerMaxHealth;
    _emitState();
  }

  void qaGrantXp(int amount) {
    _requireQaRun();
    if (amount <= 0) {
      throw ArgumentError.value(amount, 'amount', 'Must be positive.');
    }
    practiceRun = true;
    _hideOverlay(GameOverlays.qaTools);
    _hideOverlay(GameOverlays.pause);
    resumeEngine();
    addXp(amount);
    _emitState();
  }

  void qaGrantWeapon(String id) {
    _requireQaRun();
    if (!weaponDefinitionsById.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'Unknown weapon definition.');
    }
    practiceRun = true;
    _setDiscoveredWeapon(id, true);
    _emitState();
  }

  bool qaLevelUpWeapon(String id) {
    _requireQaRun();
    final weapon = weaponSystem.get(id);
    if (weapon == null || weapon.level >= 5) return false;
    practiceRun = true;
    weapon.level++;
    _emitState();
    return true;
  }

  bool qaSpawnEnemy(String id) {
    _requireQaRun();
    if (!enemyDefinitionsById.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'Unknown enemy definition.');
    }
    practiceRun = true;
    final reservedBossSlots = _currentBoss == null
        ? GameBudgets.bossEnemySlots
        : 0;
    if (activeEnemySlots >= enemySlotCap - reservedBossSlots) return false;

    EnemyComponent? available;
    for (final enemy in enemies) {
      if (!enemy.active) {
        available = enemy;
        break;
      }
    }
    if (available == null) return false;

    available.activate(
      id: id,
      spawnPosition: _randomPositionAroundPlayer(),
      round: round,
    );
    _emitState();
    return true;
  }

  void qaClearNormalEnemies() {
    _requireQaRun();
    practiceRun = true;
    for (final enemy in enemies) {
      if (enemy.active && !enemy.isBoss) enemy.deactivate();
    }
    _emitState();
  }

  bool qaAdvanceRound() {
    _requireQaRun();
    practiceRun = true;
    if (!endlessMode && round >= GameConfig.maxRounds) return false;
    for (final enemy in enemies) {
      if (enemy.active) enemy.deactivate();
    }
    _currentBoss = null;
    _bossRoundCleared = true;
    _advanceRound();
    return true;
  }

  void qaSpawnNextBoss() {
    _requireQaRun();
    practiceRun = true;
    for (final enemy in enemies) {
      if (enemy.active) enemy.deactivate();
    }
    _currentBoss = null;
    final interval = GameConfig.bossRoundInterval;
    round = ((round + interval - 1) ~/ interval) * interval;
    _roundAccumulator = 0;
    _spawnAccumulator = 0;
    _breatherRemaining = 0;
    _roundBannerRemaining = 0;
    _bossEnrageRemaining = 0;
    _bossRoundCleared = false;
    roundTimeRemaining = GameConfig.bossEnrageSeconds.ceil();
    _hideOverlay(GameOverlays.roundBanner);
    _trySpawnBoss();
    _emitState();
  }

  void _requireQaRun() {
    if (!GameConfig.qaToolsEnabled) {
      throw StateError('QA tools are disabled in this build.');
    }
    if (!running) throw StateError('QA tools require an active run.');
  }
}
