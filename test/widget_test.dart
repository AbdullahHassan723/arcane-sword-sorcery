import 'dart:math';

import 'package:flame/components.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:arcane_sword_sorcery/game/arcane_game.dart';
import 'package:arcane_sword_sorcery/game/audio_service.dart';
import 'package:arcane_sword_sorcery/game/game_models.dart';
import 'package:arcane_sword_sorcery/main.dart';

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
    expect(find.text('VERSION 1.0.0'), findsOneWidget);

    // Tapping BEGIN RUN starts the run and displays the HUD and Round 1 banner.
    await tester.tap(find.text('BEGIN RUN'));
    await tester.pump();
    expect(find.textContaining('ROUND 1/10'), findsOneWidget);
    expect(find.text('KILLS 0'), findsOneWidget);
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

  test('magic upgrades are gated until basic magic is discovered', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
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
