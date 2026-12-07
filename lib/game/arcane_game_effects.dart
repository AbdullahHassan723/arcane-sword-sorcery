part of 'arcane_game.dart';

extension ArcaneGameEffects on ArcaneGame {
  void addFloatingText(
    Vector2 position,
    String text,
    Color color, {
    double fontSize = 22,
    double duration = 0.7,
    bool isDamageNumber = false,
  }) {
    _damageTexts.removeWhere((floatingText) => floatingText.isRemoved);
    if (isDamageNumber && _damageTexts.length >= GameBudgets.damageNumbers) {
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
    gems.removeWhere((gem) => gem.isRemoved);
    final gem = XpGemComponent(position: position, value: value);
    gems.add(gem);
    world.add(gem);
    if (gems.length > GameBudgets.xpGemMergeThreshold) {
      _mergeNearbyXpGems();
      _mergeOverflowXpGems();
    }
  }

  ProjectileComponent spawnProjectile({
    required ProjectileType type,
    required Vector2 start,
    required Vector2 direction,
    Vector2? target,
    double damage = 0,
    double? speed,
    double? distance,
    double? projectileRadius,
    double? explosionRadius,
    double? knockback,
    String? sourceWeaponId,
    Set<String> damageTags = const {},
    Vector2? sourcePosition,
  }) {
    final projectile = trySpawnProjectile(
      type: type,
      start: start,
      direction: direction,
      target: target,
      damage: damage,
      speed: speed,
      distance: distance,
      projectileRadius: projectileRadius,
      explosionRadius: explosionRadius,
      knockback: knockback,
      sourceWeaponId: sourceWeaponId,
      damageTags: damageTags,
      sourcePosition: sourcePosition,
    );
    if (projectile == null) throw const ProjectileCapacityException();
    return projectile;
  }

  ProjectileComponent? trySpawnProjectile({
    required ProjectileType type,
    required Vector2 start,
    required Vector2 direction,
    Vector2? target,
    double damage = 0,
    double? speed,
    double? distance,
    double? projectileRadius,
    double? explosionRadius,
    double? knockback,
    String? sourceWeaponId,
    Set<String> damageTags = const {},
    Vector2? sourcePosition,
  }) {
    ProjectileComponent? projectile;
    for (final pooled in _projectilePool) {
      if (!pooled.active) {
        projectile = pooled;
        break;
      }
    }

    if (projectile == null) {
      if (_projectilePool.length >= GameBudgets.projectiles) return null;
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
      if (_updatingComponents) {
        _pendingProjectileMounts.add(projectile);
      } else {
        world.add(projectile);
      }
    }

    projectile.activate(
      type: type,
      start: start,
      direction: direction,
      target: target,
      damage: damage,
      speed: speed,
      distance: distance,
      projectileRadius: projectileRadius,
      explosionRadius: explosionRadius,
      knockback: knockback,
      sourceWeaponId: sourceWeaponId,
      damageTags: damageTags,
      sourcePosition: sourcePosition,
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

  InfernoExplosionComponent spawnInfernoExplosion(
    Vector2 position, {
    double damage = 18,
    double radius = 120,
    double knockback = 24,
    String sourceWeaponId = 'inferno_burst',
    Set<String> damageTags = const {'arcane', 'fire', 'aoe'},
    Vector2? sourcePosition,
  }) {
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
    effect.activate(
      position,
      damage: damage,
      radius: radius,
      knockback: knockback,
      sourceWeaponId: sourceWeaponId,
      damageTags: damageTags,
      sourcePosition: sourcePosition,
    );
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

  void _mergeOverflowXpGems() {
    while (gems.length > GameBudgets.maxXpGems) {
      final overflow = gems.removeLast();
      XpGemComponent? nearest;
      var nearestDistance = double.infinity;
      for (final candidate in gems) {
        final distance = candidate.position.distanceToSquared(
          overflow.position,
        );
        if (distance < nearestDistance) {
          nearest = candidate;
          nearestDistance = distance;
        }
      }
      if (nearest == null) {
        gems.add(overflow);
        return;
      }
      nearest.merge(overflow);
      overflow.removeFromParent();
    }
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
}

final class ProjectileCapacityException implements Exception {
  const ProjectileCapacityException();
}
