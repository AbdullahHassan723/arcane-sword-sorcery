import 'package:flame/components.dart';

import '../arcane_components.dart';
import '../arcane_game.dart';
import '../data/weapon_defs.dart';
import '../systems/damage_system.dart';
import 'weapon_instance.dart';

class WeaponContext {
  WeaponContext(this.game);

  final ArcaneGame game;
  final List<EnemyComponent> enemyScratch = [];

  Vector2 get playerPosition => game.player.position;

  Vector2 get aimDirection => game.player.aimDirection;

  WeaponInstance? weapon(String id) => game.weaponSystem.get(id);

  double stat(String weaponId, String key) {
    final instance = weapon(weaponId);
    if (instance == null) {
      throw StateError('Weapon "$weaponId" is not owned.');
    }
    return instance.stat(key);
  }

  List<EnemyComponent> enemiesInRange(Vector2 center, double range) {
    enemyScratch.clear();
    final rangeSquared = range * range;
    for (final enemy in game.enemies) {
      if (!enemy.active ||
          enemy.position.distanceToSquared(center) > rangeSquared) {
        continue;
      }
      enemyScratch.add(enemy);
    }
    return enemyScratch;
  }

  EnemyComponent? nearestEnemyInRange(Vector2 center, double range) {
    final rangeSquared = range * range;
    EnemyComponent? nearest;
    var nearestDistanceSquared = rangeSquared;
    for (final enemy in game.enemies) {
      if (!enemy.active) continue;
      final distanceSquared = enemy.position.distanceToSquared(center);
      if (distanceSquared > rangeSquared ||
          (nearest != null && distanceSquared >= nearestDistanceSquared)) {
        continue;
      }
      nearest = enemy;
      nearestDistanceSquared = distanceSquared;
    }
    return nearest;
  }

  void dealDamage({
    required EnemyComponent target,
    required WeaponInstance weapon,
    required Vector2 sourcePosition,
    required Vector2 knockbackDirection,
    required double knockback,
  }) {
    game.damage.deal(
      DamageEvent(
        target: target,
        amount: weapon.stat('damage'),
        tags: weapon.definition.tags,
        sourceWeaponId: weapon.definition.id,
        sourcePosition: sourcePosition,
        knockback: knockback,
        knockbackDirection: knockbackDirection,
      ),
    );
  }

  ProjectileComponent? spawnProjectile({
    required WeaponInstance weapon,
    required ProjectileType type,
    required Vector2 direction,
    Vector2? target,
  }) {
    return game.trySpawnProjectile(
      type: type,
      start: playerPosition + direction * weapon.stat('spawnOffset'),
      direction: direction,
      target: target,
      damage: weapon.stat('damage'),
      speed: weapon.stat('speed'),
      distance: weapon.stat('range'),
      projectileRadius: weapon.stat('radius'),
      explosionRadius: weapon.stat('explosionRadius'),
      knockback: weapon.stat('knockback'),
      sourceWeaponId: weapon.definition.id,
      damageTags: weapon.definition.tags,
      sourcePosition: playerPosition,
    );
  }

  WeaponProjectileKind? getProjectileKind(WeaponInstance weapon) =>
      weapon.definition.projectileKind;
}
