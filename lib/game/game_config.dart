/// V1 gameplay tuning values kept separate from runtime systems.
abstract final class GameConfig {
  static const maxRounds = 10;
  static const int roundDurationSeconds = 75;
  static const roundBreatherSeconds = 3.0;
  static const roundBannerSeconds = 2.5;

  static const initialXpRequirement = 10;
  static const xpRequirementGrowth = 1.25;
  static const scorePerKill = 10;
  static const scorePerLevel = 25;

  static const baseSpawnRate = 1.0;
  static const spawnRatePerRound = 0.25;
  static const maxSpawnsPerFrame = 3;
  static const enemyPoolSize = 200;
  static const webEnemyPoolSize = 120;
  static const enemySpawnMinDistance = 1120.0;
  static const enemySpawnDistanceRange = 160.0;
  static const enemyRelocationDistance = 2000.0;

  static const enemyHealthGrowthPerRound = 0.15;
  static const enemyDamageGrowthPerRound = 0.08;
  static const enemyDistanceGrowthPer1000 = 0.1;
}
