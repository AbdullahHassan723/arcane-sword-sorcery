import 'dart:math';

import 'package:flame/components.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arcane_sword_sorcery/game/arcane_game.dart';
import 'package:arcane_sword_sorcery/game/arcane_components.dart';
import 'package:arcane_sword_sorcery/game/audio_service.dart';
import 'package:arcane_sword_sorcery/game/game_models.dart';
import 'package:arcane_sword_sorcery/game/game_persistence.dart';
import 'package:arcane_sword_sorcery/main.dart';

class _RecordingAudioService implements AudioService {
  _RecordingAudioService(this.initializeResult);

  final bool initializeResult;
  var playCount = 0;
  var isDisposed = false;

  @override
  Future<bool> init() async => initializeResult;

  @override
  void play(GameSfx sfx, {double volume = 1.0}) {
    playCount++;
  }

  @override
  Future<void> dispose() async {
    isDisposed = true;
  }
}

class _MemoryGamePersistence implements GamePersistence {
  var settingsWriteResult = true;
  var recordWriteResult = true;
  final Map<BestRecord, int> savedRecords = {};

  @override
  Future<GameSettings> loadSettings({
    required bool defaultTouchControls,
  }) async => GameSettings(
    masterVolume: 1.0,
    touchControlsEnabled: defaultTouchControls,
  );

  @override
  Future<BestRecords> loadBestRecords() async =>
      const BestRecords(highScore: 0, kills: 0, timeSeconds: 0);

  @override
  Future<bool> saveSettings({
    required double masterVolume,
    required bool touchControlsEnabled,
  }) async => settingsWriteResult;

  @override
  Future<bool> saveBestRecord(BestRecord record, int value) async {
    if (recordWriteResult) savedRecords[record] = value;
    return recordWriteResult;
  }
}

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  final stopwatch = Stopwatch()..start();
  while (finder.evaluate().isEmpty &&
      stopwatch.elapsed < const Duration(seconds: 10)) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
  expect(finder, findsOneWidget);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('main menu renders with BEGIN RUN and SETTINGS', (tester) async {
    await tester.pumpWidget(
      const ArcaneApp(audioService: SilentAudioService()),
    );
    await _pumpUntilFound(tester, find.text('BEGIN RUN'));

    expect(find.byType(MaterialApp), findsOneWidget);
    expect(find.text('ARCANE SWORD'), findsOneWidget);
    expect(find.text('BEGIN RUN'), findsOneWidget);
    expect(find.text('SETTINGS'), findsOneWidget);
    expect(find.text('QUIT GAME'), findsOneWidget);
    expect(find.text('VERSION 1.0.0'), findsNothing);

    // Tapping BEGIN RUN starts the run and displays the HUD and Round 1 banner.
    await tester.tap(find.text('BEGIN RUN'));
    await tester.pump();
    expect(find.textContaining('ROUND 1/10'), findsOneWidget);
    expect(find.text('KILLS 0'), findsOneWidget);
  });

  test(
    'audio fallback activates when the preferred backend is unavailable',
    () async {
      final primary = _RecordingAudioService(false);
      final fallback = _RecordingAudioService(true);
      final audio = FallbackAudioService(primary: primary, fallback: fallback);

      expect(await audio.init(), isTrue);
      audio.play(GameSfx.hit);
      expect(primary.playCount, 0);
      expect(fallback.playCount, 1);

      await audio.dispose();
      expect(primary.isDisposed, isTrue);
      expect(fallback.isDisposed, isTrue);
    },
  );

  test('persistence write failures are reported to the player', () async {
    final persistence = _MemoryGamePersistence()
      ..settingsWriteResult = false
      ..recordWriteResult = false;
    final game = ArcaneGame(
      audioService: const SilentAudioService(),
      persistence: persistence,
    );

    await expectLater(
      game.saveSettings(),
      throwsA(isA<GamePersistenceWriteException>()),
    );

    game
      ..startRun()
      ..kills = 1
      ..endRun();
    await Future<void>.delayed(Duration.zero);

    expect(game.persistenceError, contains('may not be retained'));
    expect(persistence.savedRecords, isEmpty);
  });

  test('XP increases level, preserves remainder, and queues multi-levels', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.running = false;
    game.xp = 0;
    game.xpForNextLevel = 10;
    game.level = 1;

    game.addXp(10);
    expect(game.level, 2);
    expect(game.xp, 0);
    expect(game.xpForNextLevel, 13);

    // 13 + 17 = 30 XP -> level 4 with 0 remainder
    game.addXp(30);
    expect(game.level, 4);
    expect(game.xp, 0);
    expect(game.xpForNextLevel, 22);
    expect(game.pendingLevelUps, 3);
  });

  test('completing round 10 opens a victory state', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();
    game.round = 10;

    game.update(75);

    expect(game.running, isFalse);
    expect(game.won, isTrue);
  });

  test('round countdown is rounded up from the round accumulator', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();

    game.update(0.25);
    expect(game.roundTimeRemaining, 75);

    game.update(1.0);
    expect(game.roundTimeRemaining, 74);
  });

  test('damage floating text is capped at 40 and keeps the newest numbers', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();

    for (var i = 0; i < 45; i++) {
      game.addFloatingText(
        game.player.position,
        '$i',
        const Color(0xFFFFFFFF),
        isDamageNumber: true,
      );
    }

    final damageTexts = game.world.children
        .query<FloatingTextComponent>()
        .where((text) => text.isDamageNumber)
        .toList();
    expect(damageTexts, hasLength(40));
    expect(damageTexts.map((text) => text.text), isNot(contains('0')));
    expect(damageTexts.map((text) => text.text), contains('44'));
  });

  test('XP gems merge nearby above the population threshold', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();
    final position = game.player.position.clone() + Vector2(500, 0);

    for (var i = 0; i < 301; i++) {
      game.spawnXpGem(position.clone(), 1);
    }

    expect(game.gems, hasLength(1));
    expect(game.gems.single.value, 301);
  });

  test('XP collection removes gems in place and preserves their value', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();
    for (var i = 0; i < 4; i++) {
      game.spawnXpGem(game.player.position.clone(), 1);
    }

    game.update(0);

    expect(game.gems, isEmpty);
    expect(game.xp, 4);
  });

  test('inferno targets the nearest enemy in the densest nearby group', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();
    game.hasInferno = true;
    game.infernoCooldown = 0.01;

    final clusteredEnemies = game.enemies.take(3).toList();
    for (var i = 0; i < clusteredEnemies.length; i++) {
      clusteredEnemies[i].activate(
        type: EnemyType.swarmer,
        spawnPosition: game.player.position + Vector2(150 + i * 30, 0),
        round: 1,
      );
    }
    game.enemies[3].activate(
      type: EnemyType.swarmer,
      spawnPosition: game.player.position + Vector2(0, 400),
      round: 1,
    );

    game.update(0.02);
    game.update(0.21);

    final infernoBolt = game.projectiles
        .where((projectile) => projectile.type == ProjectileType.inferno)
        .single;
    expect(
      infernoBolt.target!.x,
      closeTo(clusteredEnemies.first.position.x, 1e-6),
    );
    expect(
      infernoBolt.target!.y,
      closeTo(clusteredEnemies.first.position.y, 1e-6),
    );
  });

  test('projectiles and effects reuse released component instances', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();

    final projectile = game.spawnProjectile(
      type: ProjectileType.magic,
      start: Vector2(100, 100),
      direction: Vector2(1, 0),
    );
    game.releaseProjectile(projectile);
    final reusedProjectile = game.spawnProjectile(
      type: ProjectileType.magic,
      start: Vector2(200, 200),
      direction: Vector2(0, 1),
    );
    expect(identical(reusedProjectile, projectile), isTrue);
    expect(reusedProjectile.position, Vector2(200, 200));

    final impact = game.spawnImpactBurst(Vector2(100, 100));
    game.releaseImpactBurst(impact);
    expect(identical(game.spawnImpactBurst(Vector2.zero()), impact), isTrue);

    final explosion = game.spawnInfernoExplosion(Vector2(100, 100));
    game.releaseInfernoExplosion(explosion);
    expect(
      identical(game.spawnInfernoExplosion(Vector2.zero()), explosion),
      isTrue,
    );

    final scorch = game.spawnScorchMark(Vector2(100, 100));
    game.releaseScorchMark(scorch);
    expect(identical(game.spawnScorchMark(Vector2.zero()), scorch), isTrue);
  });

  test('run end and victory transitions only happen once', () {
    var endStateChanges = 0;
    final defeatedGame = ArcaneGame(
      audioService: const SilentAudioService(),
      onStateChanged: (_) => endStateChanges++,
    )..startRun();

    defeatedGame.endRun();
    defeatedGame.endRun();
    defeatedGame.winRun();

    expect(defeatedGame.won, isFalse);
    expect(endStateChanges, 2);

    var victoryStateChanges = 0;
    final victoriousGame = ArcaneGame(
      audioService: const SilentAudioService(),
      onStateChanged: (_) => victoryStateChanges++,
    )..startRun();

    victoriousGame.winRun();
    victoriousGame.winRun();
    victoriousGame.endRun();

    expect(victoriousGame.won, isTrue);
    expect(victoryStateChanges, 2);
  });

  test('enemy touch and bolts do not damage after a run ends', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();
    final enemy = game.enemies.first
      ..activate(
        type: EnemyType.swarmer,
        spawnPosition: game.player.position.clone(),
        round: 1,
      );
    game.endRun();
    enemy.tryTouchPlayer();
    expect(game.playerHealth, 100);

    final bolt = ProjectileComponent.enemy(
      start: game.player.position.clone(),
      direction: Vector2.zero(),
      damage: 20,
    );
    game.projectiles.add(bolt);
    game.world.add(bolt);
    bolt.update(0);

    expect(game.playerHealth, 100);
  });

  testWidgets('round and time counters adapt to window width', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 800);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const ArcaneApp(audioService: SilentAudioService()),
    );
    await _pumpUntilFound(tester, find.text('BEGIN RUN'));

    await tester.tap(find.text('BEGIN RUN'));
    await tester.pump();

    final health = find.textContaining('HP 100');
    final round = find.text('ROUND 1/10');
    expect(
      tester.getRect(round).left,
      greaterThan(tester.getRect(health).right),
    );

    tester.view.physicalSize = const Size(500, 800);
    await tester.pump();

    expect(
      tester.getRect(round).top,
      greaterThan(tester.getRect(health).bottom),
    );
  });

  test('angleBetween computes true directed angles away from origin', () {
    final center = Vector2(2880, 1620);
    expect(angleBetween(center, Vector2(2980, 1620)), closeTo(0, 1e-6));
    expect(angleBetween(center, Vector2(2880, 1520)), closeTo(-pi / 2, 1e-6));
    expect(angleBetween(center, Vector2(2880, 1720)), closeTo(pi / 2, 1e-6));
    expect(angleBetween(center, Vector2(2780, 1620)).abs(), closeTo(pi, 1e-6));
  });

  test('isCircleInSector respects 120-degree arc and enemy hit radius', () {
    // Directly ahead within reach
    expect(
      isCircleInSector(
        circleOffset: Vector2(80, 0),
        circleRadius: 22,
        sectorRadius: 96,
        sectorAngle: 0,
      ),
      isTrue,
    );

    // Just beyond 96 px reach, overlapping via 22 px hitRadius
    expect(
      isCircleInSector(
        circleOffset: Vector2(110, 0),
        circleRadius: 22,
        sectorRadius: 96,
        sectorAngle: 0,
      ),
      isTrue,
    );

    // Behind player
    expect(
      isCircleInSector(
        circleOffset: Vector2(-80, 0),
        circleRadius: 22,
        sectorRadius: 96,
        sectorAngle: 0,
      ),
      isFalse,
    );

    // Out of reach
    expect(
      isCircleInSector(
        circleOffset: Vector2(130, 0),
        circleRadius: 22,
        sectorRadius: 96,
        sectorAngle: 0,
      ),
      isFalse,
    );
  });

  test(
    'computeTwinBoltAngles spreads 12 deg on single target or aims multi',
    () {
      final single = computeTwinBoltAngles([0.0], 3);
      expect(single.length, 3);
      expect(single[0], closeTo(-pi / 15, 1e-6));
      expect(single[1], closeTo(0.0, 1e-6));
      expect(single[2], closeTo(pi / 15, 1e-6));

      final multi = computeTwinBoltAngles([0.2, 1.4, -0.5], 3);
      expect(multi, [0.2, 1.4, -0.5]);
    },
  );

  test('round and distance scaling match design doc values', () {
    expect(roundHealthMultiplier(1), closeTo(1.0, 1e-6));
    expect(roundHealthMultiplier(10), closeTo(2.35, 1e-6));
    expect(roundDamageMultiplier(1), closeTo(1.0, 1e-6));
    expect(roundDamageMultiplier(10), closeTo(1.72, 1e-6));
    expect(distanceScaleMultiplier(0), closeTo(1.0, 1e-6));
    expect(distanceScaleMultiplier(1000), closeTo(1.1, 1e-6));
  });

  test('startRun places 4 discoveries inside arena and pre-allocates pool', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();

    expect(game.enemies.length, 200);
    expect(game.enemies.every((e) => !e.active), isTrue);
    expect(game.discoveries.length, 4);

    final center = Vector2(
      ArcaneGame.arenaCenter.dx,
      ArcaneGame.arenaCenter.dy,
    );
    final distances = game.discoveries
        .map((d) => d.position.distanceTo(center))
        .toList();

    // All discoveries strictly inside arena bounds
    for (final d in game.discoveries) {
      expect(
        d.position.x,
        inInclusiveRange(32, ArcaneGame.arenaSize.width - 32),
      );
      expect(
        d.position.y,
        inInclusiveRange(32, ArcaneGame.arenaSize.height - 32),
      );
    }
    expect(distances[0], closeTo(700, 10));
    expect(distances[1], closeTo(1400, 10));
    expect(distances[2], closeTo(2200, 10));
    expect(distances[3], closeTo(3000, 20));
  });

  test('enemy pool is retained and deactivated between runs', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();
    final pooledEnemy = game.enemies.first;
    pooledEnemy.activate(
      type: EnemyType.bruiser,
      spawnPosition: game.player.position.clone(),
      round: 1,
    );

    game.startRun();

    expect(game.enemies, hasLength(200));
    expect(identical(game.enemies.first, pooledEnemy), isTrue);
    expect(game.enemies.every((enemy) => !enemy.active), isTrue);
  });

  test('enemy separation spreads neighbors without overlap', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();
    final spawnPosition = game.player.position.clone() + Vector2(300, 0);
    final clusteredEnemies = game.enemies.take(4).toList();
    for (final enemy in clusteredEnemies) {
      enemy.activate(
        type: EnemyType.swarmer,
        spawnPosition: spawnPosition,
        round: 1,
      );
    }

    game.update(1 / 60);

    for (var i = 0; i < clusteredEnemies.length; i++) {
      for (var j = i + 1; j < clusteredEnemies.length; j++) {
        expect(
          clusteredEnemies[i].position.distanceTo(clusteredEnemies[j].position),
          greaterThan(0),
        );
      }
    }
  });

  test('bruiser hit radius matches the documented proportion', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();
    final bruiser = game.enemies.first;
    bruiser.activate(
      type: EnemyType.bruiser,
      spawnPosition: game.player.position.clone(),
      round: 1,
    );

    expect(bruiser.hitRadius, 28);
  });

  test('sword-only play can hit casters in rounds 8 through 10', () {
    for (var round = 8; round <= 10; round++) {
      final game = ArcaneGame(audioService: const SilentAudioService());
      game.startRun();
      game.round = round;
      final caster = game.enemies.first
        ..activate(
          type: EnemyType.caster,
          spawnPosition: game.player.position + Vector2(450, 0),
          round: round,
        );

      for (var frame = 0; frame < 600 && caster.active; frame++) {
        const dt = 1 / 60;
        caster.update(dt);
        game.player.update(dt);
        game.player.updateSword(dt);
      }

      expect(caster.health, lessThan(caster.maxHealth), reason: 'round $round');
    }
  });

  test('enemy spawner catches up at most three spawns per frame', () {
    final game = ArcaneGame(
      audioService: const SilentAudioService(),
      random: Random(42),
    );
    game.startRun();

    game.update(10);
    expect(game.enemies.where((enemy) => enemy.active), hasLength(3));

    game.update(0);
    expect(game.enemies.where((enemy) => enemy.active), hasLength(6));
  });

  test('enemy spawn rate follows the configured rate for each round', () {
    final expectedSpawnsByRound = [1, 1, 1, 1, 2, 2, 2, 2, 3, 3];

    for (var round = 1; round <= 10; round++) {
      final game = ArcaneGame(
        audioService: const SilentAudioService(),
        random: Random(42),
      );
      game.startRun();
      game.round = round;

      game.update(1);

      expect(
        game.enemies.where((enemy) => enemy.active),
        hasLength(expectedSpawnsByRound[round - 1]),
        reason: 'round $round',
      );
    }
  });

  test('enemy type mix follows the configured round bands', () {
    for (final round in [1, 2]) {
      for (final roll in [0.0, 0.74, 0.75, 0.99]) {
        expect(enemyTypeForSpawn(round, roll), EnemyType.swarmer);
      }
    }

    for (final round in [3, 4]) {
      expect(enemyTypeForSpawn(round, 0.749), EnemyType.swarmer);
      expect(enemyTypeForSpawn(round, 0.75), EnemyType.bruiser);
    }

    for (final round in [5, 10]) {
      expect(enemyTypeForSpawn(round, 0.599), EnemyType.swarmer);
      expect(enemyTypeForSpawn(round, 0.6), EnemyType.bruiser);
      expect(enemyTypeForSpawn(round, 0.799), EnemyType.bruiser);
      expect(enemyTypeForSpawn(round, 0.8), EnemyType.caster);
    }
  });

  test('spawns skipped at the active enemy cap are not queued', () {
    final game = ArcaneGame(
      audioService: const SilentAudioService(),
      random: Random(42),
    );
    game.startRun();
    for (final enemy in game.enemies) {
      enemy
        ..active = true
        ..position.setValues(5000, 3000);
    }

    game.update(1);
    expect(game.enemies.where((enemy) => enemy.active), hasLength(200));

    game.enemies.first.deactivate();
    game.update(0);

    expect(game.enemies.where((enemy) => enemy.active), hasLength(199));
  });

  test('enemy spawns near a wall stay at their intended distance', () {
    final game = ArcaneGame(
      audioService: const SilentAudioService(),
      random: Random(42),
    );
    game.startRun();
    game.player.position.setValues(100, ArcaneGame.arenaCenter.dy);

    game.update(1);

    final spawned = game.enemies.where((enemy) => enemy.active).single;
    final distance = spawned.position.distanceTo(game.player.position);
    expect(distance, inInclusiveRange(1120, 1280));
    expect(distance, greaterThanOrEqualTo(1100));
    expect(
      spawned.position.x,
      inInclusiveRange(32, ArcaneGame.arenaSize.width - 32),
    );
    expect(
      spawned.position.y,
      inInclusiveRange(32, ArcaneGame.arenaSize.height - 32),
    );
    expect(spawned.position.x, greaterThan(32));
  });

  test('enemy spawn positions repeat with the same random seed', () {
    Vector2 spawnPosition(int seed) {
      final game = ArcaneGame(
        audioService: const SilentAudioService(),
        random: Random(seed),
      );
      game.startRun();
      game.update(1);
      return game.enemies.firstWhere((enemy) => enemy.active).position.clone();
    }

    final first = spawnPosition(42);
    final second = spawnPosition(42);
    expect(second.x, first.x);
    expect(second.y, first.y);
  });

  test('far enemies relocate near a wall without being clamped onto it', () {
    final game = ArcaneGame(
      audioService: const SilentAudioService(),
      random: Random(42),
    );
    game.startRun();
    game.player.position.setValues(100, ArcaneGame.arenaCenter.dy);
    final farEnemies = game.enemies.take(16).toList();
    for (final enemy in farEnemies) {
      enemy
        ..active = true
        ..position.setValues(4000, ArcaneGame.arenaCenter.dy);
    }

    game.update(0);

    for (final enemy in farEnemies) {
      final distance = enemy.position.distanceTo(game.player.position);
      expect(distance, inInclusiveRange(1120, 1280));
      expect(enemy.position.x, greaterThan(32));
    }
  });

  test('magic upgrades are gated until basic magic is discovered', () {
    final game = ArcaneGame(
      audioService: const SilentAudioService(),
      random: Random(42),
    );
    game.startRun();
    game.pendingLevelUps = 1;
    game.hasMagic = false;

    for (var i = 0; i < 20; i++) {
      game.pendingLevelUps = 1;
      game.openLevelUp();
      expect(
        game.offeredUpgrades.any(
          (u) => u.id == 'arcane' || u.id == 'quick' || u.id == 'twin',
        ),
        isFalse,
      );
      game.overlays.remove(GameOverlays.upgrade);
    }

    game.hasMagic = true;
    final seenIds = <String>{};
    for (var i = 0; i < 40; i++) {
      game.pendingLevelUps = 1;
      game.openLevelUp();
      seenIds.addAll(game.offeredUpgrades.map((u) => u.id));
      game.overlays.remove(GameOverlays.upgrade);
    }
    expect(seenIds, containsAll(['arcane', 'quick', 'twin']));
  });

  test(
    'barrier absorbs hits, shatters at 0, and pushes enemies on respawn',
    () {
      final game = ArcaneGame(audioService: const SilentAudioService());
      game.startRun();
      game.hasBarrier = true;
      game.barrierHealth = 60;
      game.barrierBroken = false;

      game.damageBarrier(60);
      expect(game.barrierBroken, isTrue);
      expect(game.barrierHealth, 0);
      expect(game.barrierRespawnTimer, 5.0);

      // Place an active enemy right next to the player
      final enemy = game.enemies.first;
      enemy.activate(
        type: EnemyType.swarmer,
        spawnPosition: game.player.position + Vector2(40, 0),
        round: 1,
      );

      // Simulate 5.1 seconds passing for barrier respawn
      game.update(2.6);
      game.update(2.6);

      expect(game.barrierBroken, isFalse);
      expect(game.barrierHealth, 60);
      expect(
        enemy.position.distanceTo(game.player.position),
        greaterThanOrEqualTo(160 + enemy.hitRadius),
      );
    },
  );

  test('lifecycle focus loss pauses active run and clears joystick', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();
    game.joystickInput.setValues(0.8, -0.5);

    expect(game.paused, isFalse);

    // Alt-tab / window focus loss triggers inactive/hidden/paused
    game.lifecycleStateChange(AppLifecycleState.inactive);
    expect(game.paused, isTrue);
    expect(game.joystickInput.length2, 0);

    // Returning focus does not auto-resume mid-fight
    game.lifecycleStateChange(AppLifecycleState.resumed);
    expect(game.paused, isTrue);
  });

  test('focus loss does not pause during upgrade selection or menu', () {
    final game = ArcaneGame(audioService: const SilentAudioService());

    // On menu (not running)
    game.lifecycleStateChange(AppLifecycleState.inactive);
    expect(game.paused, isFalse);

    // During upgrade selection
    game.startRun();
    game.pendingLevelUps = 1;
    game.openLevelUp();
    expect(game.pausedForUpgrade, isTrue);
    game.lifecycleStateChange(AppLifecycleState.hidden);
    expect(game.pausedForUpgrade, isTrue);
  });

  testWidgets('alt-tabbing mid-run shows PAUSED overlay until RESUME tapped', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ArcaneApp(audioService: SilentAudioService()),
    );
    await _pumpUntilFound(tester, find.text('BEGIN RUN'));

    await tester.tap(find.text('BEGIN RUN'));
    await tester.pump();
    expect(find.text('PAUSED'), findsNothing);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(find.text('PAUSED'), findsOneWidget);
    expect(find.text('RESUME'), findsOneWidget);

    // Resuming app lifecycle keeps PAUSED visible so player can ready up
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(find.text('PAUSED'), findsOneWidget);

    await tester.tap(find.text('RESUME'));
    await tester.pump();
    expect(find.text('PAUSED'), findsNothing);
  });

  testWidgets('held movement key is restored after pause and resume', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.keyboard, (call) async {
      if (call.method == 'getKeyboardState') {
        return {
          PhysicalKeyboardKey.keyD.usbHidUsage: LogicalKeyboardKey.keyD.keyId,
        };
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.keyboard, null),
    );

    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();
    final startX = game.player.position.x;

    await tester.sendKeyDownEvent(LogicalKeyboardKey.keyD);
    game.lifecycleStateChange(AppLifecycleState.inactive);
    expect(game.paused, isTrue);

    // The app missed key-up while unfocused; the OS still reports D held.
    await tester.sendKeyUpEvent(LogicalKeyboardKey.keyD);
    game.lifecycleStateChange(AppLifecycleState.resumed);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    expect(
      HardwareKeyboard.instance.logicalKeysPressed,
      contains(LogicalKeyboardKey.keyD),
    );

    game.togglePause();
    game.update(0.1);
    expect(game.player.position.x, greaterThan(startX));
  });
}
