import 'dart:math';

import 'package:flame/components.dart';

import 'data/definitions.dart';
import 'game_config.dart';

export 'data/definitions.dart'
    show
        BossDef,
        AchievementCondition,
        AchievementDef,
        ArenaDef,
        DiscoveryDef,
        DiscoveryType,
        EnemyBehavior,
        EnemyDef,
        EnemyType,
        PlayerClassDef,
        PlayerBaseStats,
        PlayerTraitDef,
        PlayerTraitEffect,
        RelicDef,
        RelicEffect,
        RelicRarity,
        SpriteSizeTier,
        SpawnTable,
        Upgrade,
        UpgradeEffect,
        WeaponDef,
        WeaponProjectileKind,
        WeaponTargeting,
        infernoWeapon,
        magicWeapon,
        swordWeapon,
        achievementDefinitions,
        arenaDefinitions,
        bossDefinitions,
        bossDefinitionForRound,
        discoveryDefinitions,
        enemyDefinitions,
        enemyDefinitionsById,
        enemyIdForSpawn,
        playerClassDefinitions,
        enemyTypeForSpawn,
        playerBaseStats,
        relicDefinitions,
        spawnTable,
        upgradePool,
        weaponDefinitions,
        weaponDefinitionsById,
        validateGameDefinitions;

/// Identifiers for Flame widget overlays.
abstract final class GameOverlays {
  static const menu = 'menu';
  static const hud = 'hud';
  static const pause = 'pause';
  static const upgrade = 'upgrade';
  static const gameOver = 'gameOver';
  static const settings = 'settings';
  static const roundBanner = 'roundBanner';
  static const debug = 'debug';
  static const qaTools = 'qaTools';
}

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
    this.debugVisible = false,
    this.practiceRun = false,
    this.qaInvulnerable = false,
    this.qaFastForward = false,
    this.fps = 0,
    this.activeEnemyCount = 0,
    this.activeProjectileCount = 0,
    this.activeGemCount = 0,
    this.floatingTextCount = 0,
    this.isBossRound = false,
    this.bossName,
    this.bossHealth = 0,
    this.bossMaxHealth = 0,
    this.bossEnraged = false,
    this.bossEnrageRemaining = 0,
    this.endlessMode = false,
    this.endlessUnlocked = false,
    this.goldEarned = 0,
    this.bossesDefeated = 0,
    this.relicsHeld = const [],
    this.className = GameConfig.defaultClassName,
    this.arenaName = GameConfig.defaultArenaName,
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
  final bool debugVisible;
  final bool practiceRun;
  final bool qaInvulnerable;
  final bool qaFastForward;
  final double fps;
  final int activeEnemyCount;
  final int activeProjectileCount;
  final int activeGemCount;
  final int floatingTextCount;
  final bool isBossRound;
  final String? bossName;
  final double bossHealth;
  final double bossMaxHealth;
  final bool bossEnraged;
  final double bossEnrageRemaining;
  final bool endlessMode;
  final bool endlessUnlocked;
  final int goldEarned;
  final int bossesDefeated;
  final List<String> relicsHeld;
  final String className;
  final String arenaName;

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
