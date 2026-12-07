import 'package:flame/components.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:arcane_sword_sorcery/game/arcane_game.dart';
import 'package:arcane_sword_sorcery/game/arcane_components.dart';
import 'package:arcane_sword_sorcery/game/audio_service.dart';
import 'package:arcane_sword_sorcery/game/game_models.dart';
import 'package:arcane_sword_sorcery/game/weapons/weapon_instance.dart';
import 'package:arcane_sword_sorcery/game/weapons/weapon_system.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every weapon definition resolves to a registered behavior', () {
    final system = WeaponSystem();
    expect(
      weaponDefinitions.every(
        (definition) => system.hasBehavior(definition.behaviorId),
      ),
      isTrue,
    );
  });

  test('weapon instances resolve V2 level scaling from definitions', () {
    final sword = WeaponInstance(swordWeapon);
    const damageByLevel = [10.0, 12.0, 14.0, 16.0, 18.0];
    const cooldownByLevel = [1.0, 0.92, 0.846, 0.779, 0.716];

    for (var level = 1; level <= 5; level++) {
      sword.level = level;
      expect(sword.stat('damage'), damageByLevel[level - 1]);
      expect(sword.stat('cooldown'), closeTo(cooldownByLevel[level - 1], 1e-6));
    }
  });

  test('V1 sword base stats and hit damage remain unchanged', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();
    final enemy = game.enemies.first
      ..activate(
        id: 'swarmer',
        spawnPosition: game.player.position + Vector2(90, 0),
        round: 1,
      );

    expect(playerBaseStats.sword.baseDamage, 10);
    expect(playerBaseStats.sword.baseCooldown, 1);
    expect(playerBaseStats.sword.params['reach'], 96);

    final sword = game.weaponSystem.get(swordWeapon.id)!;
    game.weaponSystem.update(game.weaponContext, 0);
    expect(sword.cooldownTimer, 1);
    game.weaponSystem.update(game.weaponContext, 0.11);

    expect(enemy.health, closeTo(enemy.maxHealth - 10, 1e-6));
  });

  test('Stronger Sword discovery preserves its one-time V1 modifiers', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();
    final discovery = discoveryDefinitions.firstWhere(
      (definition) => definition.type == DiscoveryType.strongerSword,
    );
    game.player.position.setValues(
      discovery.position.dx,
      discovery.position.dy,
    );

    game.update(0);

    final sword = game.weaponSystem.get(swordWeapon.id)!;
    expect(game.hasStrongerSword, isTrue);
    expect(sword.stat('damage'), 15);
    expect(sword.stat('cooldown'), closeTo(0.9, 1e-6));
    expect(sword.stat('reach'), closeTo(110.4, 1e-6));
  });

  test(
    'arcane upgrades apply to Inferno now and when it is later discovered',
    () {
      final game = ArcaneGame(audioService: const SilentAudioService());
      game.startRun();
      game.hasMagic = true;
      final arcanePower = upgradePool.firstWhere(
        (upgrade) => upgrade.id == 'arcane',
      );

      game.chooseUpgrade(arcanePower);
      expect(
        game.weaponSystem.get(magicWeapon.id)!.stat('damage'),
        closeTo(9.6, 1e-6),
      );

      game.hasInferno = true;
      expect(
        game.weaponSystem.get(infernoWeapon.id)!.stat('damage'),
        closeTo(21.6, 1e-6),
      );
    },
  );

  test('V1 Basic Magic bolt still deals 8 damage', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();
    final enemy = game.enemies.first
      ..activate(
        id: 'swarmer',
        spawnPosition: game.player.position + Vector2(100, 0),
        round: 1,
      );

    expect(playerBaseStats.magic.baseDamage, 8);
    expect(playerBaseStats.magic.baseCooldown, 1.5);

    final bolt = game.spawnProjectile(
      type: ProjectileType.magic,
      start: game.player.position + Vector2(24, 0),
      direction: Vector2(1, 0),
    );
    bolt.update(0.1);

    expect(enemy.health, closeTo(enemy.maxHealth - 8, 1e-6));
  });

  test('V1 Inferno Burst explosion still deals 18 damage', () {
    final game = ArcaneGame(audioService: const SilentAudioService());
    game.startRun();
    final enemy = game.enemies.first
      ..activate(
        id: 'swarmer',
        spawnPosition: game.player.position + Vector2(100, 0),
        round: 1,
      )
      ..maxHealth = 100
      ..health = 100;

    expect(playerBaseStats.inferno.baseDamage, 18);
    expect(playerBaseStats.inferno.baseCooldown, 2.5);

    final explosion = game.spawnInfernoExplosion(enemy.position.clone());
    explosion.update(0.05);

    expect(enemy.health, 82);
  });
}
