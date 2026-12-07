import 'package:flame/components.dart';

import '../arcane_components.dart';

class DamageEvent {
  const DamageEvent({
    required this.target,
    required this.amount,
    required this.tags,
    required this.sourceWeaponId,
    required this.sourcePosition,
    required this.knockback,
    required this.knockbackDirection,
    this.statusEffectId,
  });

  final EnemyComponent target;
  final double amount;
  final Set<String> tags;
  final String sourceWeaponId;
  final Vector2 sourcePosition;
  final double knockback;
  final Vector2 knockbackDirection;
  final String? statusEffectId;
}

class DamageSystem {
  void deal(DamageEvent event) {
    if (!event.amount.isFinite || event.amount <= 0) {
      throw ArgumentError.value(event.amount, 'amount', 'Must be positive.');
    }
    event.target.applyDamage(
      event.amount,
      event.knockbackDirection,
      event.knockback,
    );
  }
}
