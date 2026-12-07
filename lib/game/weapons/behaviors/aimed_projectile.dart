import 'dart:math';

import 'package:flame/components.dart';

import '../../arcane_components.dart';
import '../../audio_service.dart';
import '../../game_models.dart';
import '../weapon_behavior.dart';
import '../weapon_context.dart';
import '../weapon_instance.dart';

class AimedProjectileBehavior implements WeaponBehavior {
  final List<EnemyComponent> _targets = [];
  final List<double> _targetAngles = [];

  @override
  void update(WeaponContext context, WeaponInstance weapon, double dt) {
    if (weapon.isCasting) {
      weapon.castTimer -= dt;
      if (weapon.castTimer <= 0) {
        weapon.isCasting = false;
        _fire(context, weapon);
      }
      return;
    }

    weapon.cooldownTimer += dt;
    if (weapon.cooldownTimer < weapon.stat('cooldown')) return;

    final target = _chooseTarget(context, weapon);
    if (target == null) return;

    weapon.cooldownTimer = 0;
    weapon.isCasting = true;
    weapon.castTimer = weapon.stat('windup');
    switch (weapon.definition.projectileKind) {
      case WeaponProjectileKind.magic:
        context.game.player.magicGlowTimer = weapon.stat('windup') + 0.1;
      case WeaponProjectileKind.inferno:
        context.game.player.infernoGlowTimer = weapon.stat('windup') + 0.1;
        context.game.playSfx(GameSfx.infernoCast);
      case null:
        throw StateError('Aimed projectile weapon is missing its kind.');
    }
  }

  EnemyComponent? _chooseTarget(WeaponContext context, WeaponInstance weapon) {
    final range = weapon.stat('range');
    if (weapon.definition.targeting == WeaponTargeting.densestCluster) {
      const noTarget = -1;
      var bestNeighborCount = noTarget;
      var bestDistanceSquared = double.infinity;
      EnemyComponent? best;
      final clusterRadiusSquared =
          weapon.stat('clusterRadius') * weapon.stat('clusterRadius');
      final rangeSquared = range * range;
      for (final candidate in context.game.enemies) {
        if (!candidate.active) continue;
        final distanceSquared = candidate.position.distanceToSquared(
          context.playerPosition,
        );
        if (distanceSquared > rangeSquared) continue;
        var neighborCount = 0;
        for (final enemy in context.game.enemies) {
          if (enemy.active &&
              enemy.position.distanceToSquared(candidate.position) <=
                  clusterRadiusSquared) {
            neighborCount++;
          }
        }
        if (neighborCount > bestNeighborCount ||
            (neighborCount == bestNeighborCount &&
                distanceSquared < bestDistanceSquared)) {
          best = candidate;
          bestNeighborCount = neighborCount;
          bestDistanceSquared = distanceSquared;
        }
      }
      return best;
    }
    return context.nearestEnemyInRange(context.playerPosition, range);
  }

  void _fire(WeaponContext context, WeaponInstance weapon) {
    switch (weapon.definition.projectileKind) {
      case WeaponProjectileKind.magic:
        _fireMagic(context, weapon);
      case WeaponProjectileKind.inferno:
        _fireInferno(context, weapon);
      case null:
        throw StateError('Aimed projectile weapon is missing its kind.');
    }
  }

  void _fireMagic(WeaponContext context, WeaponInstance weapon) {
    _targets
      ..clear()
      ..addAll(
        context.enemiesInRange(context.playerPosition, weapon.stat('range')),
      );
    if (_targets.isEmpty) return;
    _targets.sort(
      (a, b) => a.position
          .distanceToSquared(context.playerPosition)
          .compareTo(b.position.distanceToSquared(context.playerPosition)),
    );
    _targetAngles
      ..clear()
      ..addAll(
        _targets.map(
          (target) => angleBetween(context.playerPosition, target.position),
        ),
      );
    final angles = computeTwinBoltAngles(
      _targetAngles,
      weapon.stat('projectileCount').round(),
    );
    context.game.playSfx(GameSfx.magicCast);
    for (final angle in angles) {
      final direction = Vector2(cos(angle), sin(angle));
      context.spawnProjectile(
        weapon: weapon,
        type: ProjectileType.magic,
        direction: direction,
      );
    }
  }

  void _fireInferno(WeaponContext context, WeaponInstance weapon) {
    final target = _chooseTarget(context, weapon);
    if (target == null) return;
    final direction = target.position - context.playerPosition;
    if (direction.length2 > 0) direction.normalize();
    context.spawnProjectile(
      weapon: weapon,
      type: ProjectileType.inferno,
      direction: direction,
      target: target.position.clone(),
    );
  }
}
