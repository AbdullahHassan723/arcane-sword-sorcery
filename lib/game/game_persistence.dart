import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

const saveV2PreferenceKey = 'save_v2';

class SaveData {
  const SaveData({
    this.version = 2,
    this.highScore = 0,
    this.bestKills = 0,
    this.bestTimeSeconds = 0,
    this.masterVolume = 1,
    this.touchControlsEnabled = false,
    this.endlessUnlocked = false,
  });

  static const defaultData = SaveData();

  final int version;
  final int highScore;
  final int bestKills;
  final int bestTimeSeconds;
  final double masterVolume;
  final bool touchControlsEnabled;
  final bool endlessUnlocked;

  Map<String, Object> toJson() => {
    'version': version,
    'high_score': highScore,
    'best_kills': bestKills,
    'best_time_seconds': bestTimeSeconds,
    'master_volume': masterVolume,
    'touch_controls_enabled': touchControlsEnabled,
    'endless_unlocked': endlessUnlocked,
  };

  factory SaveData.fromJson(Object? value) {
    if (value is! Map<String, dynamic> ||
        value['version'] is! int ||
        value['version'] != 2) {
      throw const FormatException('Save data must be a version 2 object.');
    }

    int readInt(String key) {
      final result = value[key];
      if (result is! int || result < 0) {
        throw FormatException('Save field "$key" must be a non-negative int.');
      }
      return result;
    }

    final volume = value['master_volume'];
    if (volume is! num || !volume.isFinite || volume < 0 || volume > 1) {
      throw const FormatException(
        'Save field "master_volume" must be between 0 and 1.',
      );
    }
    final touchControls = value['touch_controls_enabled'];
    if (touchControls is! bool) {
      throw const FormatException(
        'Save field "touch_controls_enabled" must be a bool.',
      );
    }
    final endlessUnlocked = value['endless_unlocked'] ?? false;
    if (endlessUnlocked is! bool) {
      throw const FormatException(
        'Save field "endless_unlocked" must be a bool.',
      );
    }

    return SaveData(
      version: 2,
      highScore: readInt('high_score'),
      bestKills: readInt('best_kills'),
      bestTimeSeconds: readInt('best_time_seconds'),
      masterVolume: volume.toDouble(),
      touchControlsEnabled: touchControls,
      endlessUnlocked: endlessUnlocked,
    );
  }

  SaveData copyWith({
    int? highScore,
    int? bestKills,
    int? bestTimeSeconds,
    double? masterVolume,
    bool? touchControlsEnabled,
    bool? endlessUnlocked,
  }) => SaveData(
    highScore: highScore ?? this.highScore,
    bestKills: bestKills ?? this.bestKills,
    bestTimeSeconds: bestTimeSeconds ?? this.bestTimeSeconds,
    masterVolume: masterVolume ?? this.masterVolume,
    touchControlsEnabled: touchControlsEnabled ?? this.touchControlsEnabled,
    endlessUnlocked: endlessUnlocked ?? this.endlessUnlocked,
  );
}

abstract interface class SaveRepository {
  Future<SaveData> load({required bool defaultTouchControls});
  Future<void> save(SaveData data);
}

class SharedPrefsSaveRepository implements SaveRepository {
  Future<SharedPreferences> get _preferences => SharedPreferences.getInstance();

  @override
  Future<SaveData> load({required bool defaultTouchControls}) async {
    final preferences = await _preferences;
    final serialized = preferences.getString(saveV2PreferenceKey);
    if (serialized != null) {
      try {
        return SaveData.fromJson(jsonDecode(serialized));
      } on FormatException catch (error, stackTrace) {
        debugPrint('Invalid V2 save data; using defaults: $error\n$stackTrace');
        return SaveData(touchControlsEnabled: defaultTouchControls);
      }
    }

    final oldVolume = preferences.getDouble('master_volume') ?? 1;
    final migrated = SaveData(
      highScore: preferences.getInt('high_score') ?? 0,
      bestKills: preferences.getInt('best_kills') ?? 0,
      bestTimeSeconds: preferences.getInt('best_time_seconds') ?? 0,
      masterVolume: oldVolume.isFinite
          ? oldVolume.clamp(0.0, 1.0).toDouble()
          : 1,
      touchControlsEnabled:
          preferences.getBool('touch_controls_enabled') ?? defaultTouchControls,
    );
    try {
      await save(migrated);
    } on SaveWriteException catch (error, stackTrace) {
      debugPrint(
        'Could not persist migrated V1 save data; retaining it in memory: '
        '$error\n$stackTrace',
      );
    } on PlatformException catch (error, stackTrace) {
      debugPrint(
        'Could not persist migrated V1 save data; retaining it in memory: '
        '$error\n$stackTrace',
      );
    } on MissingPluginException catch (error, stackTrace) {
      debugPrint(
        'Could not persist migrated V1 save data; retaining it in memory: '
        '$error\n$stackTrace',
      );
    }
    return migrated;
  }

  @override
  Future<void> save(SaveData data) async {
    if (data.version != 2) {
      throw ArgumentError.value(data.version, 'version', 'Must be 2.');
    }
    final preferences = await _preferences;
    final saved = await preferences.setString(
      saveV2PreferenceKey,
      jsonEncode(data.toJson()),
    );
    if (!saved) throw const SaveWriteException();
  }
}

class MemorySaveRepository implements SaveRepository {
  MemorySaveRepository({SaveData? initialData, this.writeEnabled = true})
    : data = initialData ?? SaveData.defaultData,
      _hasData = initialData != null;

  SaveData data;
  bool writeEnabled;
  bool _hasData;

  @override
  Future<SaveData> load({required bool defaultTouchControls}) async =>
      !_hasData ? SaveData(touchControlsEnabled: defaultTouchControls) : data;

  @override
  Future<void> save(SaveData next) async {
    if (!writeEnabled) throw const SaveWriteException();
    data = next;
    _hasData = true;
  }
}

final class SaveWriteException implements Exception {
  const SaveWriteException();
}
