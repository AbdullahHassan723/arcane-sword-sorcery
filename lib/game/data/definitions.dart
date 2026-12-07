import 'dart:ui';

import '../game_config.dart';
import 'weapon_defs.dart';

export 'weapon_defs.dart'
    show
        WeaponDef,
        WeaponProjectileKind,
        WeaponTargeting,
        infernoWeapon,
        magicWeapon,
        swordWeapon,
        weaponDefinitions,
        weaponDefinitionsById;

enum EnemyType { swarmer, bruiser, caster }

enum EnemyBehavior { chase, ranged }

enum DiscoveryType { basicMagic, strongerSword, barrier, infernoBurst }

enum SpriteSizeTier {
  small(16),
  medium(32),
  large(64),
  huge(96),
  giant(128);

  const SpriteSizeTier(this.sourcePixels);

  final int sourcePixels;

  int get displayPixels => (sourcePixels * GameConfig.spriteScale).round();
}

enum UpgradeEffect {
  swordDamage,
  swordCooldown,
  swordReach,
  magicDamage,
  magicCooldown,
  magicProjectiles,
  vitality,
  moveSpeed,
  healthRegen,
  damageReduction,
  pickupRadius,
  xpBonus,
}

class EnemyDef {
  const EnemyDef({
    required this.id,
    required this.sheet,
    required this.fallbackSprite,
    required this.frameWidth,
    required this.frameHeight,
    required this.frameCount,
    required this.health,
    required this.damage,
    required this.speed,
    required this.xp,
    required this.hitRadius,
    required this.behavior,
    required this.firstRound,
    required this.fallbackColor,
    this.keepDistanceMin,
    this.keepDistanceMax,
    this.shotInterval,
    this.projectileRange,
  });

  final String id;
  final String sheet;
  final String fallbackSprite;
  final int frameWidth;
  final int frameHeight;
  final int frameCount;
  final double health;
  final double damage;
  final double speed;
  final int xp;
  final double hitRadius;
  final EnemyBehavior behavior;
  final int firstRound;
  final double? keepDistanceMin;
  final double? keepDistanceMax;
  final double? shotInterval;
  final double? projectileRange;
  final Color fallbackColor;

  bool get isRanged => behavior == EnemyBehavior.ranged;
}

class BossDef {
  const BossDef({
    required this.id,
    required this.name,
    required this.enemyId,
    required this.spriteSheet,
    this.frameCount = 2,
    this.healthMultiplier = 10,
    this.damageMultiplier = 2,
    this.spriteScale = 1,
    this.hitRadiusMultiplier = 2,
    this.spriteTier = SpriteSizeTier.large,
  });

  final String id;
  final String name;
  final String enemyId;
  final String spriteSheet;
  final int frameCount;
  final double healthMultiplier;
  final double damageMultiplier;
  final double spriteScale;
  final double hitRadiusMultiplier;
  final SpriteSizeTier spriteTier;
}

const bossDefinitions = <BossDef>[
  BossDef(
    id: 'iron_warden',
    name: 'Iron Warden',
    enemyId: 'bruiser',
    spriteSheet: 'boss_iron_warden.png',
    spriteTier: SpriteSizeTier.large,
  ),
  BossDef(
    id: 'void_caster',
    name: 'Void Caster',
    enemyId: 'caster',
    spriteSheet: 'boss_void_caster.png',
    spriteTier: SpriteSizeTier.huge,
  ),
  BossDef(
    id: 'arcane_sovereign',
    name: 'Arcane Sovereign',
    enemyId: 'bruiser',
    spriteSheet: 'boss_arcane_sovereign.png',
    spriteTier: SpriteSizeTier.giant,
  ),
];

BossDef bossDefinitionForRound(int round) {
  if (!GameConfig.isBossRound(round)) {
    throw ArgumentError.value(round, 'round', 'Not a boss round.');
  }
  final cycle =
      (round ~/ GameConfig.bossRoundInterval - 1) % bossDefinitions.length;
  return bossDefinitions[cycle];
}

const enemyDefinitions = <EnemyDef>[
  EnemyDef(
    id: 'swarmer',
    sheet: 'swarmer_sheet.png',
    fallbackSprite: 'swarmer.png',
    frameWidth: 16,
    frameHeight: 16,
    frameCount: 2,
    health: 15,
    damage: 5,
    speed: 240,
    xp: 1,
    hitRadius: 22,
    behavior: EnemyBehavior.chase,
    firstRound: 1,
    fallbackColor: Color(0xFF7DCC74),
  ),
  EnemyDef(
    id: 'bruiser',
    sheet: 'bruiser_sheet.png',
    fallbackSprite: 'bruiser.png',
    frameWidth: 20,
    frameHeight: 20,
    frameCount: 2,
    health: 80,
    damage: 15,
    speed: 140,
    xp: 5,
    hitRadius: 28,
    behavior: EnemyBehavior.chase,
    firstRound: 3,
    fallbackColor: Color(0xFFB85C38),
  ),
  EnemyDef(
    id: 'caster',
    sheet: 'caster_sheet.png',
    fallbackSprite: 'caster.png',
    frameWidth: 16,
    frameHeight: 16,
    frameCount: 2,
    health: 30,
    damage: 10,
    speed: 160,
    xp: 3,
    hitRadius: 24,
    behavior: EnemyBehavior.ranged,
    firstRound: 5,
    keepDistanceMin: 448,
    keepDistanceMax: 512,
    shotInterval: 2.5,
    projectileRange: 640,
    fallbackColor: Color(0xFF9B7BFF),
  ),
];

final Map<String, EnemyDef> enemyDefinitionsById = Map.unmodifiable({
  for (final definition in enemyDefinitions) definition.id: definition,
});

class SpawnTable {
  const SpawnTable({
    required this.firstRound,
    this.lastRound,
    required this.weights,
  });

  final int firstRound;
  final int? lastRound;
  final Map<String, int> weights;

  bool containsRound(int round) =>
      round >= firstRound && (lastRound == null || round <= lastRound!);

  String choose(double roll) {
    var threshold = 0.0;
    for (final entry in weights.entries) {
      threshold += entry.value / 100;
      if (roll < threshold) return entry.key;
    }
    return weights.keys.last;
  }
}

const spawnTable = <SpawnTable>[
  SpawnTable(firstRound: 1, lastRound: 2, weights: {'swarmer': 100}),
  SpawnTable(
    firstRound: 3,
    lastRound: 4,
    weights: {'swarmer': 75, 'bruiser': 25},
  ),
  SpawnTable(
    firstRound: 5,
    lastRound: 10,
    weights: {'swarmer': 60, 'bruiser': 20, 'caster': 20},
  ),
  SpawnTable(
    firstRound: 11,
    weights: {'swarmer': 60, 'bruiser': 20, 'caster': 20},
  ),
];

String enemyIdForSpawn(int round, double roll) {
  if (!roll.isFinite || roll < 0 || roll > 1) {
    throw ArgumentError.value(roll, 'roll', 'Must be between 0 and 1.');
  }
  for (final table in spawnTable) {
    if (table.containsRound(round)) return table.choose(roll);
  }
  throw ArgumentError.value(round, 'round', 'No spawn table for this round.');
}

EnemyType enemyTypeForSpawn(int round, double roll) =>
    EnemyType.values.byName(enemyIdForSpawn(round, roll));

class DiscoveryDef {
  const DiscoveryDef({
    required this.type,
    required this.name,
    required this.position,
  });

  final DiscoveryType type;
  final String name;
  final Offset position;
}

const discoveryDefinitions = <DiscoveryDef>[
  DiscoveryDef(
    type: DiscoveryType.basicMagic,
    name: 'Basic Magic',
    position: Offset(3440, 1200),
  ),
  DiscoveryDef(
    type: DiscoveryType.strongerSword,
    name: 'Stronger Sword',
    position: Offset(1760, 2460),
  ),
  DiscoveryDef(
    type: DiscoveryType.barrier,
    name: 'Barrier',
    position: Offset(4760, 480),
  ),
  DiscoveryDef(
    type: DiscoveryType.infernoBurst,
    name: 'Inferno Burst',
    position: Offset(280, 140),
  ),
];

class PlayerBaseStats {
  const PlayerBaseStats({
    required this.maxHealth,
    required this.moveSpeed,
    required this.xpPickupRadius,
    this.healthRegen = 0,
    this.damageReduction = 0,
    this.xpBonus = 0,
    required this.sword,
    required this.magic,
    required this.inferno,
    required this.barrierHealth,
  });

  final double maxHealth;
  final double moveSpeed;
  final double xpPickupRadius;
  final double healthRegen;
  final double damageReduction;
  final double xpBonus;
  final WeaponDef sword;
  final WeaponDef magic;
  final WeaponDef inferno;
  final double barrierHealth;
}

const playerBaseStats = PlayerBaseStats(
  maxHealth: 100,
  moveSpeed: 320,
  xpPickupRadius: 192,
  sword: swordWeapon,
  magic: magicWeapon,
  inferno: infernoWeapon,
  barrierHealth: 60,
);

class Upgrade {
  const Upgrade({
    required this.id,
    required this.name,
    required this.description,
    required this.maxLevel,
    required this.effect,
    required this.value,
  });

  final String id;
  final String name;
  final String description;
  final int maxLevel;
  final UpgradeEffect effect;
  final double value;
}

const upgradePool = <Upgrade>[
  Upgrade(
    id: 'keen',
    name: 'Keen Edge',
    description: '+20% sword damage',
    maxLevel: 5,
    effect: UpgradeEffect.swordDamage,
    value: 1.2,
  ),
  Upgrade(
    id: 'swift',
    name: 'Swift Strikes',
    description: '-10% sword cooldown',
    maxLevel: 5,
    effect: UpgradeEffect.swordCooldown,
    value: 0.9,
  ),
  Upgrade(
    id: 'reach',
    name: 'Long Reach',
    description: '+15% sword reach',
    maxLevel: 3,
    effect: UpgradeEffect.swordReach,
    value: 1.15,
  ),
  Upgrade(
    id: 'arcane',
    name: 'Arcane Power',
    description: '+20% magic damage',
    maxLevel: 5,
    effect: UpgradeEffect.magicDamage,
    value: 1.2,
  ),
  Upgrade(
    id: 'quick',
    name: 'Quick Cast',
    description: '-10% magic cooldown',
    maxLevel: 5,
    effect: UpgradeEffect.magicCooldown,
    value: 0.9,
  ),
  Upgrade(
    id: 'twin',
    name: 'Twin Bolt',
    description: '+1 magic projectile',
    maxLevel: 3,
    effect: UpgradeEffect.magicProjectiles,
    value: 1,
  ),
  Upgrade(
    id: 'vitality',
    name: 'Vitality',
    description: '+20 max health and heal 20',
    maxLevel: 5,
    effect: UpgradeEffect.vitality,
    value: 20,
  ),
  Upgrade(
    id: 'fleet',
    name: 'Fleet Foot',
    description: '+8% move speed',
    maxLevel: 4,
    effect: UpgradeEffect.moveSpeed,
    value: 1.08,
  ),
  Upgrade(
    id: 'recovery',
    name: 'Recovery',
    description: '+0.5 health per second',
    maxLevel: 3,
    effect: UpgradeEffect.healthRegen,
    value: 0.5,
  ),
  Upgrade(
    id: 'iron',
    name: 'Iron Skin',
    description: '-5% damage taken',
    maxLevel: 4,
    effect: UpgradeEffect.damageReduction,
    value: 0.05,
  ),
  Upgrade(
    id: 'magnet',
    name: 'Magnet',
    description: '+25% XP pickup radius',
    maxLevel: 4,
    effect: UpgradeEffect.pickupRadius,
    value: 1.25,
  ),
  Upgrade(
    id: 'scholar',
    name: 'Scholar',
    description: '+10% XP gained',
    maxLevel: 3,
    effect: UpgradeEffect.xpBonus,
    value: 0.1,
  ),
];

enum RelicRarity { common, rare, epic }

enum RelicEffect {
  swordBurn,
  goldBonus,
  bossDamageBonus,
  moveSpeedBonus,
  roundStartHeal,
  gemMagnet,
  extraUpgradeChoice,
  healPerKills,
  lightningOnHits,
  revive,
  damageTradeoff,
  doubleWeaponChance,
}

class RelicDef {
  const RelicDef({
    required this.id,
    required this.name,
    required this.rarity,
    required this.effect,
    required this.value,
    this.secondaryValue = 0,
  });

  final String id;
  final String name;
  final RelicRarity rarity;
  final RelicEffect effect;
  final double value;
  final double secondaryValue;
}

enum PlayerTraitEffect {
  damageReduction,
  spellCooldownMultiplier,
  pickupRadiusMultiplier,
  evasionChance,
}

class PlayerTraitDef {
  const PlayerTraitDef({
    required this.id,
    required this.effect,
    required this.value,
    this.secondaryValue = 0,
  });

  final String id;
  final PlayerTraitEffect effect;
  final double value;
  final double secondaryValue;
}

class PlayerClassDef {
  const PlayerClassDef({
    required this.id,
    required this.name,
    required this.sprite,
    required this.spriteTier,
    required this.startingWeaponId,
    required this.baseHealth,
    required this.baseMoveSpeed,
    required this.traits,
    required this.unlockCondition,
  });

  final String id;
  final String name;
  final String sprite;
  final SpriteSizeTier spriteTier;
  final String startingWeaponId;
  final double baseHealth;
  final double baseMoveSpeed;
  final List<PlayerTraitDef> traits;
  final String unlockCondition;
}

class ArenaDef {
  const ArenaDef({
    required this.id,
    required this.name,
    required this.width,
    required this.height,
    required this.tileSet,
    required this.hazards,
    required this.spawnTables,
    required this.discoveries,
    required this.unlockCondition,
  });

  final String id;
  final String name;
  final double width;
  final double height;
  final String tileSet;
  final List<String> hazards;
  final List<SpawnTable> spawnTables;
  final List<DiscoveryDef> discoveries;
  final String unlockCondition;
}

enum AchievementCondition {
  winRun,
  reachRound,
  defeatBoss,
  defeatBosses,
  noDamageBoss,
  killElites,
  collectRelics,
  holdWeapons,
  surviveWithoutBarrierBreak,
  hitEnemiesWithInferno,
}

class AchievementDef {
  const AchievementDef({
    required this.id,
    required this.name,
    required this.description,
    required this.condition,
    this.target = 1,
    this.rewardGold = 0,
    this.unlockId,
  });

  final String id;
  final String name;
  final String description;
  final AchievementCondition condition;
  final int target;
  final int rewardGold;
  final String? unlockId;
}

const relicDefinitions = <RelicDef>[];
const playerClassDefinitions = <PlayerClassDef>[];
const arenaDefinitions = <ArenaDef>[];
const achievementDefinitions = <AchievementDef>[];

abstract final class AssetReferences {
  static const sprites = <String>[
    'bruiser.png',
    'bruiser_sheet.png',
    'boss_arcane_sovereign.png',
    'boss_iron_warden.png',
    'boss_void_caster.png',
    'caster.png',
    'caster_sheet.png',
    'enemy_bolt.png',
    'floor_tiles.png',
    'inferno.png',
    'inferno_bolt.png',
    'inferno_explosion.png',
    'magic.png',
    'magic_bolt.png',
    'magic_impact.png',
    'player.png',
    'player_sheet.png',
    'scorch_mark.png',
    'shrines.png',
    'swarmer.png',
    'swarmer_sheet.png',
    'sword_slash.png',
    'xp.png',
  ];
}

List<String> validateGameDefinitions({
  required Set<String> existingSpriteAssets,
  List<EnemyDef> enemies = enemyDefinitions,
  List<BossDef> bosses = bossDefinitions,
  List<WeaponDef> weapons = weaponDefinitions,
  List<Upgrade> upgrades = upgradePool,
  List<DiscoveryDef> discoveries = discoveryDefinitions,
  List<RelicDef> relics = relicDefinitions,
  List<PlayerClassDef> classes = playerClassDefinitions,
  List<ArenaDef> arenas = arenaDefinitions,
  List<AchievementDef> achievements = achievementDefinitions,
  List<SpawnTable> spawnTables = spawnTable,
}) {
  final errors = <String>[];

  void validateIds(String type, Iterable<String> ids) {
    final idList = ids.toList();
    if (idList.any((id) => id.trim().isEmpty)) {
      errors.add('$type definition ids must not be empty.');
    }
    if (idList.toSet().length != idList.length) {
      errors.add('$type definition ids must be unique.');
    }
  }

  bool isFinitePositive(double value) => value.isFinite && value > 0;
  final enemiesById = {
    for (final definition in enemies) definition.id: definition,
  };

  validateIds('Enemy', enemies.map((definition) => definition.id));
  validateIds('Boss', bosses.map((definition) => definition.id));
  validateIds('Weapon', weapons.map((definition) => definition.id));
  validateIds('Upgrade', upgrades.map((definition) => definition.id));
  validateIds('Relic', relics.map((definition) => definition.id));
  validateIds('Class', classes.map((definition) => definition.id));
  validateIds('Arena', arenas.map((definition) => definition.id));
  validateIds('Achievement', achievements.map((definition) => definition.id));

  for (final boss in bosses) {
    if (boss.name.trim().isEmpty ||
        boss.spriteSheet.trim().isEmpty ||
        boss.frameCount <= 0 ||
        !isFinitePositive(boss.healthMultiplier) ||
        !isFinitePositive(boss.damageMultiplier) ||
        !isFinitePositive(boss.spriteScale) ||
        !isFinitePositive(boss.hitRadiusMultiplier)) {
      errors.add('Boss "${boss.id}" has invalid name or multipliers.');
    }
    if (!existingSpriteAssets.contains(boss.spriteSheet)) {
      errors.add(
        'Boss "${boss.id}" references missing sprite "${boss.spriteSheet}".',
      );
    }
    if (!enemiesById.containsKey(boss.enemyId)) {
      errors.add(
        'Boss "${boss.id}" references unknown enemy "${boss.enemyId}".',
      );
    }
  }

  final discoveryTypes = discoveries
      .map((definition) => definition.type)
      .toSet();
  if (discoveryTypes.length != discoveries.length) {
    errors.add('Discovery types must be unique.');
  }

  for (final weapon in weapons) {
    if (weapon.id.trim().isEmpty ||
        weapon.name.trim().isEmpty ||
        weapon.tags.isEmpty ||
        weapon.behaviorId.trim().isEmpty ||
        !weapon.baseDamage.isFinite ||
        weapon.baseDamage < 0 ||
        !weapon.baseCooldown.isFinite ||
        weapon.baseCooldown < 0 ||
        weapon.params.values.any((value) => !value.isFinite || value < 0) ||
        weapon.levelBonuses.values.any(
          (bonus) => bonus.values.any((value) => !value.isFinite || value < 0),
        )) {
      errors.add('Weapon "${weapon.id}" has invalid stats.');
    }
  }
  final weaponIds = weapons.map((weapon) => weapon.id).toSet();
  final baseStatsAreValid =
      isFinitePositive(playerBaseStats.maxHealth) &&
      isFinitePositive(playerBaseStats.moveSpeed) &&
      isFinitePositive(playerBaseStats.xpPickupRadius) &&
      playerBaseStats.healthRegen.isFinite &&
      playerBaseStats.healthRegen >= 0 &&
      playerBaseStats.damageReduction.isFinite &&
      playerBaseStats.damageReduction >= 0 &&
      playerBaseStats.damageReduction <= 1 &&
      playerBaseStats.xpBonus.isFinite &&
      playerBaseStats.xpBonus >= 0 &&
      isFinitePositive(playerBaseStats.barrierHealth);
  if (!baseStatsAreValid) errors.add('Player base stats are invalid.');

  for (final upgrade in upgrades) {
    if (upgrade.name.trim().isEmpty ||
        upgrade.description.trim().isEmpty ||
        upgrade.maxLevel <= 0 ||
        !isFinitePositive(upgrade.value)) {
      errors.add('Upgrade "${upgrade.id}" has invalid data.');
    }
  }

  for (final definition in enemies) {
    for (final path in [definition.sheet, definition.fallbackSprite]) {
      if (!existingSpriteAssets.contains(path)) {
        errors.add(
          'Enemy "${definition.id}" references missing sprite "$path".',
        );
      }
    }
    if (definition.firstRound < 1 ||
        definition.frameWidth <= 0 ||
        definition.frameHeight <= 0 ||
        definition.frameCount <= 0 ||
        !isFinitePositive(definition.health) ||
        !definition.damage.isFinite ||
        definition.damage < 0 ||
        !isFinitePositive(definition.speed) ||
        definition.xp < 0 ||
        !isFinitePositive(definition.hitRadius)) {
      errors.add('Enemy "${definition.id}" has invalid stats or frame data.');
    }
    if (definition.isRanged &&
        (definition.keepDistanceMin == null ||
            definition.keepDistanceMax == null ||
            definition.shotInterval == null ||
            definition.projectileRange == null ||
            !definition.keepDistanceMin!.isFinite ||
            !definition.keepDistanceMax!.isFinite ||
            !isFinitePositive(definition.shotInterval!) ||
            !isFinitePositive(definition.projectileRange!) ||
            definition.keepDistanceMin! < 0 ||
            definition.keepDistanceMin! > definition.keepDistanceMax!)) {
      errors.add('Ranged enemy "${definition.id}" has invalid range data.');
    }
    if (!spawnTables.any(
      (table) =>
          table.containsRound(definition.firstRound) &&
          (table.weights[definition.id] ?? 0) > 0,
    )) {
      errors.add(
        'Enemy "${definition.id}" is not in the spawn table at firstRound.',
      );
    }
  }

  void validateSpawnTables(List<SpawnTable> tables, String owner) {
    for (final table in tables) {
      if (table.firstRound < 1 ||
          (table.lastRound != null && table.lastRound! < table.firstRound) ||
          table.weights.isEmpty) {
        errors.add('$owner has an invalid spawn-table range or empty weights.');
      }
    }
    for (var round = 1; round <= GameConfig.maxRounds; round++) {
      final matches = tables.where((table) => table.containsRound(round));
      if (matches.length != 1) {
        errors.add('$owner round $round must match exactly one spawn table.');
        continue;
      }
      final table = matches.single;
      if (table.weights.values.any((weight) => weight <= 0)) {
        errors.add('$owner round $round spawn weights must be positive.');
      }
      if (table.weights.values.fold<int>(0, (sum, weight) => sum + weight) !=
          100) {
        errors.add('$owner round $round spawn weights must total 100.');
      }
      for (final id in table.weights.keys) {
        final definition = enemiesById[id];
        if (definition == null) {
          errors.add('$owner round $round references unknown enemy "$id".');
        } else if (definition.firstRound > round) {
          errors.add(
            '$owner round $round spawns "${definition.id}" before its '
            'firstRound.',
          );
        }
      }
    }
  }

  validateSpawnTables(spawnTables, 'Spawn table');
  for (final relic in relics) {
    if (relic.name.trim().isEmpty ||
        !isFinitePositive(relic.value) ||
        !relic.secondaryValue.isFinite ||
        relic.secondaryValue < 0) {
      errors.add('Relic "${relic.id}" has invalid data.');
    }
  }

  for (final playerClass in classes) {
    if (playerClass.name.trim().isEmpty ||
        playerClass.unlockCondition.trim().isEmpty ||
        !isFinitePositive(playerClass.baseHealth) ||
        !isFinitePositive(playerClass.baseMoveSpeed)) {
      errors.add('Class "${playerClass.id}" has invalid data.');
    }
    if (!existingSpriteAssets.contains(playerClass.sprite)) {
      errors.add(
        'Class "${playerClass.id}" references missing sprite '
        '"${playerClass.sprite}".',
      );
    }
    if (!weaponIds.contains(playerClass.startingWeaponId)) {
      errors.add(
        'Class "${playerClass.id}" references unknown weapon '
        '"${playerClass.startingWeaponId}".',
      );
    }
    validateIds(
      'Trait in class "${playerClass.id}"',
      playerClass.traits.map((trait) => trait.id),
    );
    for (final trait in playerClass.traits) {
      if (!trait.value.isFinite ||
          !trait.secondaryValue.isFinite ||
          trait.value < 0 ||
          trait.secondaryValue < 0) {
        errors.add(
          'Trait "${trait.id}" in class "${playerClass.id}" has invalid data.',
        );
      }
    }
  }

  for (final arena in arenas) {
    if (arena.name.trim().isEmpty ||
        arena.unlockCondition.trim().isEmpty ||
        !isFinitePositive(arena.width) ||
        !isFinitePositive(arena.height)) {
      errors.add('Arena "${arena.id}" has invalid dimensions or metadata.');
    }
    if (!existingSpriteAssets.contains(arena.tileSet)) {
      errors.add(
        'Arena "${arena.id}" references missing tile set "${arena.tileSet}".',
      );
    }
    validateSpawnTables(arena.spawnTables, 'Arena "${arena.id}"');
    for (final discovery in arena.discoveries) {
      if (discovery.name.trim().isEmpty ||
          !discovery.position.dx.isFinite ||
          !discovery.position.dy.isFinite ||
          discovery.position.dx < 0 ||
          discovery.position.dy < 0 ||
          discovery.position.dx > arena.width ||
          discovery.position.dy > arena.height) {
        errors.add(
          'Arena "${arena.id}" has invalid discovery "${discovery.name}".',
        );
      }
    }
    if (arena.hazards.any((hazard) => hazard.trim().isEmpty)) {
      errors.add('Arena "${arena.id}" has an empty hazard id.');
    }
  }

  final unlockableIds = {
    ...weaponIds,
    ...relics.map((relic) => relic.id),
    ...classes.map((playerClass) => playerClass.id),
    ...arenas.map((arena) => arena.id),
  };
  for (final achievement in achievements) {
    if (achievement.name.trim().isEmpty ||
        achievement.description.trim().isEmpty ||
        achievement.target <= 0 ||
        achievement.rewardGold < 0 ||
        (achievement.unlockId != null &&
            achievement.unlockId!.trim().isEmpty)) {
      errors.add('Achievement "${achievement.id}" has invalid data.');
    }
    if (achievement.unlockId != null &&
        !unlockableIds.contains(achievement.unlockId)) {
      errors.add(
        'Achievement "${achievement.id}" references unknown unlock '
        '"${achievement.unlockId}".',
      );
    }
  }

  final referencedSprites = [
    ...AssetReferences.sprites,
    for (final enemy in enemies) enemy.sheet,
    for (final enemy in enemies) enemy.fallbackSprite,
    for (final playerClass in classes) playerClass.sprite,
    for (final arena in arenas) arena.tileSet,
  ];
  final spriteIds = AssetReferences.sprites.toSet();
  if (spriteIds.length != AssetReferences.sprites.length) {
    errors.add('Sprite asset references must be unique.');
  }
  for (final path in referencedSprites) {
    if (!existingSpriteAssets.contains(path)) {
      errors.add('Sprite asset "$path" does not exist.');
    }
  }
  return errors;
}
