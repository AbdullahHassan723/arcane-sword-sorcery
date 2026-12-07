import '../data/weapon_defs.dart';

class WeaponInstance {
  WeaponInstance(this.definition, {this.level = 1})
    : assert(level >= 1 && level <= 5);

  final WeaponDef definition;
  int level;
  double cooldownTimer = 0;
  double castTimer = 0;
  int castCounter = 0;
  bool isCasting = false;
  bool hasAppliedCast = false;
  bool evolved = false;
  double damageMultiplier = 1;
  double cooldownMultiplier = 1;
  double reachMultiplier = 1;
  int projectileBonus = 0;

  double stat(String key) {
    final levelBonus = definition.levelBonuses[level]?[key] ?? 0;
    switch (key) {
      case 'damage':
        return definition.baseDamage *
            (_damageLevelMultipliers[level] ?? 1.0) *
            damageMultiplier;
      case 'cooldown':
        return definition.baseCooldown *
            (_cooldownLevelMultipliers[level] ?? 1.0) *
            cooldownMultiplier;
      case 'reach':
        return (definition.params[key] ?? 0) *
            reachMultiplier *
            (definition.levelBonuses[level]?['reachMultiplier'] ?? 1);
      case 'projectileCount':
        return (definition.params[key] ?? 1) + projectileBonus + levelBonus;
      default:
        return (definition.params[key] ?? 0) + levelBonus;
    }
  }

  void reset() {
    level = 1;
    cooldownTimer = 0;
    castTimer = 0;
    castCounter = 0;
    isCasting = false;
    hasAppliedCast = false;
    evolved = false;
    damageMultiplier = 1;
    cooldownMultiplier = 1;
    reachMultiplier = 1;
    projectileBonus = 0;
  }

  static const _damageLevelMultipliers = <int, double>{
    1: 1,
    2: 1.2,
    3: 1.4,
    4: 1.6,
    5: 1.8,
  };

  static const _cooldownLevelMultipliers = <int, double>{
    1: 1,
    2: 0.92,
    3: 0.846,
    4: 0.779,
    5: 0.716,
  };
}
