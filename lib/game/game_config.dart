import 'dart:math';

/// Gameplay tuning values kept separate from runtime systems.
abstract final class GameConfig {
  static const qaToolsEnabled = bool.fromEnvironment(
    'ENABLE_QA_TOOLS',
    defaultValue: false,
  );

  static const maxRounds = 15;
  static const int roundDurationSeconds = 75;
  static const roundBreatherMinSeconds = 3.0;
  static const roundBreatherMaxSeconds = 5.0;
  static const roundBannerSeconds = 2.5;
  static const bossRoundInterval = 5;
  static const bossEnrageSeconds = 120.0;
  static const bossDamageMultiplier = 1.5;
  static const bossSpawnRateMultiplier = 0.5;
  static const defaultClassName = 'Default';
  static const defaultArenaName = 'Default';

  static const initialXpRequirement = 10;
  static const xpRequirementGrowth = 1.25;
  static const scorePerKill = 10;
  static const scorePerLevel = 25;

  static const baseSpawnRate = 1.0;
  static const spawnRatePerRound = 0.25;
  static const maxSpawnsPerFrame = 3;
  static const spriteScale = 4.0;
  static const enemySpawnMinDistance = 1120.0;
  static const enemySpawnDistanceRange = 160.0;
  static const enemyRelocationDistance = 2000.0;

  static const enemyHealthGrowthPerRound = 0.15;
  static const enemyDamageGrowthPerRound = 0.08;
  static const enemyDistanceGrowthPer1000 = 0.1;

  static bool isBossRound(int round) =>
      round > 0 && round % bossRoundInterval == 0;

  static double nextRoundBreather(Random random) =>
      roundBreatherMinSeconds +
      random.nextDouble() * (roundBreatherMaxSeconds - roundBreatherMinSeconds);
}
