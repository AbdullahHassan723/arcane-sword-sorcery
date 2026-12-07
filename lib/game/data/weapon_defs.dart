enum WeaponProjectileKind { magic, inferno }

enum WeaponTargeting { nearest, densestCluster }

class WeaponDef {
  const WeaponDef({
    required this.id,
    required this.name,
    required this.tags,
    required this.baseDamage,
    required this.baseCooldown,
    required this.behaviorId,
    this.params = const {},
    this.levelBonuses = const {},
    this.projectileKind,
    this.targeting,
    this.icon,
    this.soundId,
  });

  final String id;
  final String name;
  final Set<String> tags;
  final double baseDamage;
  final double baseCooldown;
  final String behaviorId;
  final Map<String, double> params;
  final Map<int, Map<String, double>> levelBonuses;
  final WeaponProjectileKind? projectileKind;
  final WeaponTargeting? targeting;
  final String? icon;
  final String? soundId;
}

const swordWeapon = WeaponDef(
  id: 'sword',
  name: 'Sword',
  tags: {'physical', 'melee'},
  baseDamage: 10,
  baseCooldown: 1,
  behaviorId: 'melee_arc',
  params: {
    'reach': 96,
    'triggerLead': 32,
    'arcDegrees': 120,
    'swingDuration': 0.3,
    'activeDelay': 0.1,
    'activeDuration': 0.1,
    'knockback': 16,
  },
  levelBonuses: {
    3: {'reachMultiplier': 1.1},
    5: {'arcDegrees': 150},
  },
  icon: 'sword',
  soundId: 'sword_slash',
);

const magicWeapon = WeaponDef(
  id: 'basic_magic',
  name: 'Basic Magic',
  tags: {'arcane', 'projectile'},
  baseDamage: 8,
  baseCooldown: 1.5,
  behaviorId: 'aimed_projectile',
  params: {
    'range': 480,
    'speed': 480,
    'radius': 12,
    'projectileCount': 1,
    'pierce': 0,
    'windup': 0.1,
    'spawnOffset': 24,
    'knockback': 8,
  },
  levelBonuses: {
    3: {'pierce': 1},
    5: {'projectileCount': 1},
  },
  projectileKind: WeaponProjectileKind.magic,
  targeting: WeaponTargeting.nearest,
  icon: 'basic_magic',
  soundId: 'magic_cast',
);

const infernoWeapon = WeaponDef(
  id: 'inferno_burst',
  name: 'Inferno Burst',
  tags: {'arcane', 'fire', 'aoe'},
  baseDamage: 18,
  baseCooldown: 2.5,
  behaviorId: 'aimed_projectile',
  params: {
    'range': 480,
    'clusterRadius': 120,
    'speed': 360,
    'radius': 16,
    'explosionRadius': 120,
    'projectileCount': 1,
    'windup': 0.2,
    'spawnOffset': 30,
    'knockback': 24,
  },
  levelBonuses: {
    3: {'explosionRadius': 20},
    5: {'projectileCount': 1},
  },
  projectileKind: WeaponProjectileKind.inferno,
  targeting: WeaponTargeting.densestCluster,
  icon: 'inferno_burst',
  soundId: 'inferno_cast',
);

const weaponDefinitions = <WeaponDef>[swordWeapon, magicWeapon, infernoWeapon];

final Map<String, WeaponDef> weaponDefinitionsById = Map.unmodifiable({
  for (final definition in weaponDefinitions) definition.id: definition,
});
