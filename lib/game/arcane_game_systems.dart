part of 'arcane_game.dart';

typedef _UpgradeEffectHandler = void Function(ArcaneGame game, double value);

final Map<UpgradeEffect, _UpgradeEffectHandler> _upgradeEffectHandlers = {
  UpgradeEffect.swordDamage: (game, value) => game.swordDamage *= value,
  UpgradeEffect.swordCooldown: (game, value) => game.swordCooldown *= value,
  UpgradeEffect.swordReach: (game, value) => game.swordReach *= value,
  UpgradeEffect.magicDamage: (game, value) => game.magicDamage *= value,
  UpgradeEffect.magicCooldown: (game, value) => game.magicCooldown *= value,
  UpgradeEffect.magicProjectiles: (game, value) =>
      game.magicProjectiles += value.toInt(),
  UpgradeEffect.vitality: (game, value) {
    game.playerMaxHealth += value;
    game.playerHealth = min(game.playerMaxHealth, game.playerHealth + value);
  },
  UpgradeEffect.moveSpeed: (game, value) => game.moveSpeed *= value,
  UpgradeEffect.healthRegen: (game, value) => game.healthRegen += value,
  UpgradeEffect.damageReduction: (game, value) =>
      game.damageReduction = min(0.75, game.damageReduction + value),
  UpgradeEffect.pickupRadius: (game, value) => game.xpPickupRadius *= value,
  UpgradeEffect.xpBonus: (game, value) => game.xpBonus += value,
};

extension ArcaneGameSystems on ArcaneGame {
  void _trySpawnEnemy() {
    final reservedBossSlots = _currentBoss == null
        ? GameBudgets.bossEnemySlots
        : 0;
    if (activeEnemySlots >= enemySlotCap - reservedBossSlots) return;
    EnemyComponent? slot;
    for (final enemy in enemies) {
      if (!enemy.active) {
        slot = enemy;
        break;
      }
    }
    if (slot == null) return; // Cap reached; do not queue skipped spawns.

    final roll = _random.nextDouble();
    final id = enemyIdForSpawn(round, roll);

    final position = _randomPositionAroundPlayer();
    slot.activate(id: id, spawnPosition: position, round: round);
  }

  Vector2 _randomPositionAroundPlayer() {
    late Vector2 position;
    for (var attempt = 0; attempt < 12; attempt++) {
      final angle = _random.nextDouble() * pi * 2;
      final radius =
          GameConfig.enemySpawnMinDistance +
          _random.nextDouble() * GameConfig.enemySpawnDistanceRange;
      position =
          player.position + Vector2(cos(angle) * radius, sin(angle) * radius);
      if (position.x >= 32 &&
          position.x <= ArcaneGame.arenaSize.width - 32 &&
          position.y >= 32 &&
          position.y <= ArcaneGame.arenaSize.height - 32) {
        return position;
      }
    }

    position.x = position.x.clamp(32, ArcaneGame.arenaSize.width - 32);
    position.y = position.y.clamp(32, ArcaneGame.arenaSize.height - 32);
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
      trySpawnProjectile(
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
    trySpawnProjectile(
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
            enemy.position.x = enemy.position.x.clamp(
              24,
              ArcaneGame.arenaSize.width - 24,
            );
            enemy.position.y = enemy.position.y.clamp(
              24,
              ArcaneGame.arenaSize.height - 24,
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
        final gained = (gem.value * (1 + xpBonus)).round();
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
      if (upgrade.effect == UpgradeEffect.magicDamage ||
          upgrade.effect == UpgradeEffect.magicCooldown ||
          upgrade.effect == UpgradeEffect.magicProjectiles) {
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
    final handler = _upgradeEffectHandlers[upgrade.effect];
    if (handler == null) {
      throw StateError('No handler for upgrade effect ${upgrade.effect}.');
    }
    handler(this, upgrade.value);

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
      if (enemy.position.distanceTo(player.position) >
          GameConfig.enemyRelocationDistance) {
        enemy.position.setFrom(_randomPositionAroundPlayer());
      }
    }
  }
}
