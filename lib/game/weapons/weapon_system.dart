import '../data/weapon_defs.dart';
import 'behaviors/aimed_projectile.dart';
import 'behaviors/melee_arc.dart';
import 'weapon_behavior.dart';
import 'weapon_context.dart';
import 'weapon_instance.dart';

class WeaponSystem {
  final Map<String, WeaponBehavior> _behaviors = {
    'melee_arc': MeleeArcBehavior(),
    'aimed_projectile': AimedProjectileBehavior(),
  };
  final Map<String, WeaponInstance> _ownedWeapons = {};

  Iterable<WeaponInstance> get ownedWeapons => _ownedWeapons.values;

  WeaponInstance? get(String id) => _ownedWeapons[id];

  bool has(String id) => _ownedWeapons.containsKey(id);

  bool hasBehavior(String id) => _behaviors.containsKey(id);

  WeaponInstance grant(String id) {
    final existing = _ownedWeapons[id];
    if (existing != null) return existing;
    final definition = weaponDefinitionsById[id];
    if (definition == null) {
      throw ArgumentError.value(id, 'id', 'Unknown weapon definition.');
    }
    if (!hasBehavior(definition.behaviorId)) {
      throw StateError('No behavior registered for ${definition.behaviorId}.');
    }
    final instance = WeaponInstance(definition);
    _ownedWeapons[id] = instance;
    return instance;
  }

  void remove(String id) {
    _ownedWeapons.remove(id);
  }

  void reset() {
    for (final instance in _ownedWeapons.values) {
      instance.reset();
    }
    _ownedWeapons
      ..clear()
      ..[swordWeapon.id] = WeaponInstance(swordWeapon);
  }

  void update(WeaponContext context, double dt) {
    for (final weapon in _ownedWeapons.values) {
      final behavior = _behaviors[weapon.definition.behaviorId];
      if (behavior == null) {
        throw StateError(
          'No behavior registered for ${weapon.definition.behaviorId}.',
        );
      }
      behavior.update(context, weapon, dt);
    }
  }
}
