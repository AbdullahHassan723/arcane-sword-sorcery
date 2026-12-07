import 'dart:math';

import 'package:flame/components.dart';

import '../../audio_service.dart';
import '../../game_models.dart';
import '../weapon_behavior.dart';
import '../weapon_context.dart';
import '../weapon_instance.dart';

class MeleeArcBehavior implements WeaponBehavior {
  @override
  void update(WeaponContext context, WeaponInstance weapon, double dt) {
    weapon.cooldownTimer = max(0, weapon.cooldownTimer - dt);
    if (weapon.isCasting) {
      weapon.castTimer += dt;
      if (!weapon.hasAppliedCast &&
          weapon.castTimer >= weapon.stat('activeDelay')) {
        weapon.hasAppliedCast = true;
        context.game.playSfx(GameSfx.swordSlash);
        _applyArc(context, weapon);
      }
      if (weapon.castTimer >= weapon.stat('swingDuration')) {
        weapon.isCasting = false;
        context.game.player.swordAnimation = 0;
      }
      return;
    }

    if (weapon.cooldownTimer > 0) return;
    final reach = weapon.stat('reach');
    final target = context.nearestEnemyInRange(
      context.playerPosition,
      reach + weapon.stat('triggerLead'),
    );
    if (target == null) return;

    final direction = target.position - context.playerPosition;
    final angle = direction.length2 > 0 ? atan2(direction.y, direction.x) : 0.0;
    context.game.player.beginSwordSwing(angle);
    weapon.cooldownTimer = weapon.stat('cooldown');
    weapon.castTimer = 0;
    weapon.isCasting = true;
    weapon.hasAppliedCast = false;
  }

  void _applyArc(WeaponContext context, WeaponInstance weapon) {
    final player = context.game.player;
    final reach = weapon.stat('reach');
    final arcDegrees = weapon.stat('arcDegrees');
    var hitAny = false;
    for (final enemy in context.game.enemies) {
      if (!enemy.active) continue;
      final offset = enemy.position - player.position;
      if (!isCircleInSector(
        circleOffset: offset,
        circleRadius: enemy.hitRadius,
        sectorRadius: reach,
        sectorAngle: player.swordDirection,
        sectorArc: arcDegrees * pi / 180,
      )) {
        continue;
      }
      final knockbackDirection = offset.length2 > 0
          ? offset.normalized()
          : Vector2(1, 0);
      context.dealDamage(
        target: enemy,
        weapon: weapon,
        sourcePosition: player.position,
        knockbackDirection: knockbackDirection,
        knockback: weapon.stat('knockback'),
      );
      hitAny = true;
    }
    if (!hitAny) return;
    context.game.triggerShake(intensity: 4.5, duration: 0.1);
    context.game.playSfx(GameSfx.hit);
  }
}
