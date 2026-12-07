import 'dart:math';

import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arcane_sword_sorcery/game/arcane_game.dart';
import 'package:arcane_sword_sorcery/game/audio_service.dart';
import 'package:arcane_sword_sorcery/game/game_config.dart';
import 'package:arcane_sword_sorcery/game/game_persistence.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'QA tools are gated and practice-run actions do not save scores',
    () async {
      if (!GameConfig.qaToolsEnabled) return;

      const savedData = SaveData(
        highScore: 400,
        bestKills: 12,
        bestTimeSeconds: 90,
      );
      final repository = MemorySaveRepository(initialData: savedData);
      final game = ArcaneGame(
        audioService: const SilentAudioService(),
        saveRepository: repository,
        random: Random(42),
      );

      game.startRun();
      game.openQaTools();
      expect(game.practiceRun, isTrue);

      game.kills = 20;
      game.elapsedSeconds = 120;
      game.round = GameConfig.maxRounds;
      game.qaSpawnNextBoss();
      game.currentBoss!.applyDamage(
        game.currentBoss!.health,
        Vector2.zero(),
        0,
      );
      expect(game.won, isTrue);
      expect(game.endlessUnlocked, isFalse);
      game.endRun();
      await Future<void>.delayed(Duration.zero);

      expect(repository.data.highScore, savedData.highScore);
      expect(repository.data.bestKills, savedData.bestKills);
      expect(repository.data.bestTimeSeconds, savedData.bestTimeSeconds);
    },
  );

  test('QA commands affect active gameplay through game systems', () {
    if (!GameConfig.qaToolsEnabled) return;

    final game = ArcaneGame(
      audioService: const SilentAudioService(),
      random: Random(42),
    )..startRun();

    game.openQaTools();
    game.setQaInvulnerable(true);
    game.playerHealth = 1;
    game.qaHeal();
    expect(game.playerHealth, game.playerMaxHealth);
    final enemy = game.enemies.first;
    enemy.activate(
      id: 'swarmer',
      spawnPosition: game.player.position.clone(),
      round: game.round,
    );
    game.playerHealth = 1;
    enemy.tryTouchPlayer();
    expect(game.playerHealth, 1);

    game.qaGrantWeapon('basic_magic');
    expect(game.hasMagic, isTrue);
    expect(game.qaLevelUpWeapon('basic_magic'), isTrue);
    expect(game.weaponSystem.get('basic_magic')!.level, 2);

    expect(game.qaSpawnEnemy('swarmer'), isTrue);
    game.round = 4;
    expect(game.qaAdvanceRound(), isTrue);
    expect(game.round, 5);
    game.qaSpawnNextBoss();
    expect(game.round, 5);
    expect(game.currentBoss?.isBoss, isTrue);

    game.setQaFastForward(true);
    game.update(1);
    expect(game.roundTimeRemaining, 117);
  });
}
