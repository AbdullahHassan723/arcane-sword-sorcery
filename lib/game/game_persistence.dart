import 'package:shared_preferences/shared_preferences.dart';

class GameSettings {
  const GameSettings({
    required this.masterVolume,
    required this.touchControlsEnabled,
  });

  final double masterVolume;
  final bool touchControlsEnabled;
}

class BestRecords {
  const BestRecords({
    required this.highScore,
    required this.kills,
    required this.timeSeconds,
  });

  final int highScore;
  final int kills;
  final int timeSeconds;
}

enum BestRecord { highScore, kills, timeSeconds }

abstract interface class GamePersistence {
  Future<GameSettings> loadSettings({required bool defaultTouchControls});
  Future<BestRecords> loadBestRecords();
  Future<bool> saveSettings({
    required double masterVolume,
    required bool touchControlsEnabled,
  });
  Future<bool> saveBestRecord(BestRecord record, int value);
}

class SharedPreferencesGamePersistence implements GamePersistence {
  Future<SharedPreferences> get _preferences => SharedPreferences.getInstance();

  @override
  Future<GameSettings> loadSettings({
    required bool defaultTouchControls,
  }) async {
    final preferences = await _preferences;
    return GameSettings(
      masterVolume: preferences.getDouble('master_volume') ?? 1.0,
      touchControlsEnabled:
          preferences.getBool('touch_controls_enabled') ?? defaultTouchControls,
    );
  }

  @override
  Future<BestRecords> loadBestRecords() async {
    final preferences = await _preferences;
    return BestRecords(
      highScore: preferences.getInt('high_score') ?? 0,
      kills: preferences.getInt('best_kills') ?? 0,
      timeSeconds: preferences.getInt('best_time_seconds') ?? 0,
    );
  }

  @override
  Future<bool> saveSettings({
    required double masterVolume,
    required bool touchControlsEnabled,
  }) async {
    final preferences = await _preferences;
    final volumeSaved = await preferences.setDouble(
      'master_volume',
      masterVolume,
    );
    if (!volumeSaved) return false;
    return preferences.setBool('touch_controls_enabled', touchControlsEnabled);
  }

  @override
  Future<bool> saveBestRecord(BestRecord record, int value) async {
    final preferences = await _preferences;
    final key = switch (record) {
      BestRecord.highScore => 'high_score',
      BestRecord.kills => 'best_kills',
      BestRecord.timeSeconds => 'best_time_seconds',
    };
    return preferences.setInt(key, value);
  }
}

final class GamePersistenceWriteException implements Exception {
  const GamePersistenceWriteException();
}
