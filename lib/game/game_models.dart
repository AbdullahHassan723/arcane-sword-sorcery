import 'dart:math';

import 'package:flame/components.dart';

import 'game_config.dart';

/// Enemy archetypes available in V1.
enum EnemyType { swarmer, bruiser, caster }

/// Chooses an enemy type for a spawn using a [roll] from 0.0 to 1.0.
EnemyType enemyTypeForSpawn(int round, double roll) {
  if (round <= 2) return EnemyType.swarmer;
  if (round <= 4) {
    return roll < 0.75 ? EnemyType.swarmer : EnemyType.bruiser;
  }
  if (roll < 0.6) return EnemyType.swarmer;
  return roll < 0.8 ? EnemyType.bruiser : EnemyType.caster;
}

/// Discoverable shrines/powers placed around the arena.
enum DiscoveryType { basicMagic, strongerSword, barrier, infernoBurst }

/// Identifiers for Flame widget overlays.
abstract final class GameOverlays {
  static const menu = 'menu';
  static const hud = 'hud';
  static const pause = 'pause';
  static const upgrade = 'upgrade';
  static const gameOver = 'gameOver';
  static const settings = 'settings';
  static const roundBanner = 'roundBanner';
}

/// Level-up upgrade definition.
class Upgrade {
  const Upgrade(this.id, this.name, this.description, this.maxLevel);

  final String id;
  final String name;
  final String description;
  final int maxLevel;
}

/// Complete V1 pool of 12 upgrades.
const upgradePool = <Upgrade>[
  Upgrade('keen', 'Keen Edge', '+20% sword damage', 5),
  Upgrade('swift', 'Swift Strikes', '-10% sword cooldown', 5),
  Upgrade('reach', 'Long Reach', '+15% sword reach', 3),
  Upgrade('arcane', 'Arcane Power', '+20% magic damage', 5),
  Upgrade('quick', 'Quick Cast', '-10% magic cooldown', 5),
  Upgrade('twin', 'Twin Bolt', '+1 magic projectile', 3),
  Upgrade('vitality', 'Vitality', '+20 max health and heal 20', 5),
  Upgrade('fleet', 'Fleet Foot', '+8% move speed', 4),
  Upgrade('recovery', 'Recovery', '+0.5 health per second', 3),
  Upgrade('iron', 'Iron Skin', '-5% damage taken', 4),
  Upgrade('magnet', 'Magnet', '+25% XP pickup radius', 4),
  Upgrade('scholar', 'Scholar', '+10% XP gained', 3),
];

/// Immutable snapshot of game state shared with Flutter UI overlays via Riverpod.
class HudState {
  const HudState({
    this.running = false,
    this.won = false,
    this.isPaused = false,
    this.highScore = 0,
    this.bestKills = 0,
    this.bestTimeSeconds = 0,
    this.masterVolume = 1.0,
    this.touchControlsEnabled = false,
    this.round = 1,
    this.roundTimeRemaining = GameConfig.roundDurationSeconds,
    this.elapsedSeconds = 0,
    this.kills = 0,
    this.level = 1,
    this.xp = 0,
    this.xpForNextLevel = GameConfig.initialXpRequirement,
    this.playerHealth = 100,
    this.playerMaxHealth = 100,
    this.hasMagic = false,
    this.hasStrongerSword = false,
    this.hasBarrier = false,
    this.hasInferno = false,
    this.barrierHealth = 60,
    this.barrierMaxHealth = 60,
    this.barrierBroken = false,
    this.barrierRespawnTimer = 0,
    this.breatherRemaining = 0,
    this.discoveryBannerText,
    this.offeredUpgrades = const [],
    this.upgradeLevels = const {},
  });

  final bool running;
  final bool won;
  final bool isPaused;
  final int highScore;
  final int bestKills;
  final int bestTimeSeconds;
  final double masterVolume;
  final bool touchControlsEnabled;
  final int round;
  final int roundTimeRemaining;
  final int elapsedSeconds;
  final int kills;
  final int level;
  final int xp;
  final int xpForNextLevel;
  final double playerHealth;
  final double playerMaxHealth;
  final bool hasMagic;
  final bool hasStrongerSword;
  final bool hasBarrier;
  final bool hasInferno;
  final double barrierHealth;
  final double barrierMaxHealth;
  final bool barrierBroken;
  final double barrierRespawnTimer;
  final double breatherRemaining;
  final String? discoveryBannerText;
  final List<Upgrade> offeredUpgrades;
  final Map<String, int> upgradeLevels;

  int get runScore => computeRunScore(kills, elapsedSeconds, level);
  int get elapsedMinutes => elapsedSeconds ~/ 60;
}

/// Computes the directed angle in radians from [from] to [to].
double angleBetween(Vector2 from, Vector2 to) {
  return atan2(to.y - from.y, to.x - from.x);
}

/// Computes run score combining kills, survival time, and level reached.
int computeRunScore(int kills, int elapsedSeconds, int level) {
  return kills * GameConfig.scorePerKill +
      elapsedSeconds +
      max(0, level - 1) * GameConfig.scorePerLevel;
}

/// Computes XP required for the next level (+25% rounded up).
int xpRequiredForNextLevel(int currentRequirement) {
  return (currentRequirement * GameConfig.xpRequirementGrowth).ceil();
}

/// Computes round health multiplier (+15% per round after round 1).
double roundHealthMultiplier(int round) {
  return 1.0 + GameConfig.enemyHealthGrowthPerRound * max(0, round - 1);
}

/// Computes round damage multiplier (+8% per round after round 1).
double roundDamageMultiplier(int round) {
  return 1.0 + GameConfig.enemyDamageGrowthPerRound * max(0, round - 1);
}

/// Computes distance multiplier (+10% per 1000 px from center).
double distanceScaleMultiplier(double distanceFromCenter) {
  return 1.0 +
      (max(0.0, distanceFromCenter) / 1000.0) *
          GameConfig.enemyDistanceGrowthPer1000;
}

/// Computes Twin Bolt launch angles.
///
/// Extra bolts target the next nearest enemies; if only one enemy is in range,
/// bolts fan symmetrically 12° (pi/15 rad) apart around that enemy's angle.
List<double> computeTwinBoltAngles(
  List<double> targetAngles,
  int projectileCount,
) {
  if (targetAngles.isEmpty || projectileCount <= 0) return const [];
  if (targetAngles.length == 1 && projectileCount > 1) {
    final base = targetAngles.first;
    const step = pi / 15; // 12 degrees
    final half = (projectileCount - 1) / 2.0;
    return List.generate(projectileCount, (i) => base + (i - half) * step);
  }
  return List.generate(
    projectileCount,
    (i) => targetAngles[i < targetAngles.length ? i : 0],
  );
}

/// Checks whether a circle at [circleOffset] (relative to origin) with
/// [circleRadius] overlaps a circular sector centered at origin with radius
/// [sectorRadius], facing [sectorAngle], and total angular width [sectorArc].
bool isCircleInSector({
  required Vector2 circleOffset,
  required double circleRadius,
  required double sectorRadius,
  required double sectorAngle,
  double sectorArc = 2 * pi / 3,
}) {
  final distSq = circleOffset.length2;
  final maxReach = sectorRadius + circleRadius;
  if (distSq > maxReach * maxReach) return false;
  if (distSq <= circleRadius * circleRadius) return true;

  final halfArc = sectorArc * 0.5;
  final enemyAngle = atan2(circleOffset.y, circleOffset.x);
  final delta = _normalizeAngle(enemyAngle - sectorAngle).abs();
  if (delta <= halfArc) return true;

  // Check distance from circle center to the two straight sector boundary rays.
  for (final sign in const [-1.0, 1.0]) {
    final edgeAngle = sectorAngle + sign * halfArc;
    final edgeDir = Vector2(cos(edgeAngle), sin(edgeAngle));
    final proj = circleOffset.dot(edgeDir).clamp(0.0, sectorRadius);
    final closest = edgeDir * proj;
    if ((circleOffset - closest).length2 <= circleRadius * circleRadius) {
      return true;
    }
  }
  return false;
}

double _normalizeAngle(double angle) {
  var a = angle;
  while (a > pi) {
    a -= 2 * pi;
  }
  while (a < -pi) {
    a += 2 * pi;
  }
  return a;
}
