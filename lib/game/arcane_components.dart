import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flutter/services.dart';

import 'arcane_game.dart';
import 'audio_service.dart';
import 'budgets.dart';
import 'game_config.dart';
import 'game_models.dart';
import 'systems/damage_system.dart';

final Paint _pixelPaint = Paint()
  ..filterQuality = FilterQuality.none
  ..isAntiAlias = false;

final Paint _whiteFlashPaint = Paint()
  ..filterQuality = FilterQuality.none
  ..isAntiAlias = false
  ..colorFilter = const ColorFilter.mode(Color(0xFFFFFFFF), BlendMode.srcATop);

/// Tiled pixel-art arena floor with camera culling, spawn rune ring, and borders.
class ArenaFloorComponent extends PositionComponent
    with HasGameReference<ArcaneGame> {
  ArenaFloorComponent()
    : super(
        position: Vector2.zero(),
        size: Vector2(ArcaneGame.arenaSize.width, ArcaneGame.arenaSize.height),
        priority: -10,
      );

  static const double tileSize = 64;

  @override
  void render(Canvas canvas) {
    final visible = game.camera.visibleWorldRect;
    final startX = max(0, (visible.left / tileSize).floor() - 1);
    final endX = min(
      (size.x / tileSize).ceil() - 1,
      (visible.right / tileSize).ceil() + 1,
    );
    final startY = max(0, (visible.top / tileSize).floor() - 1);
    final endY = min(
      (size.y / tileSize).ceil() - 1,
      (visible.bottom / tileSize).ceil() + 1,
    );

    final tiles = game.floorTiles;
    if (tiles.isNotEmpty) {
      for (var ty = startY; ty <= endY; ty++) {
        for (var tx = startX; tx <= endX; tx++) {
          final h = (tx * 73856093 ^ ty * 19349663) & 0xF;
          final tileIndex = h < 8
              ? 0
              : h < 12
              ? 1
              : h < 15
              ? 2
              : 3;
          tiles[tileIndex % tiles.length].render(
            canvas,
            position: Vector2(tx * tileSize, ty * tileSize),
            size: Vector2.all(tileSize),
            overridePaint: _pixelPaint,
          );
        }
      }
    } else {
      canvas.drawRect(size.toRect(), Paint()..color = const Color(0xFF212D25));
    }

    // Central spawn rune ring
    final center = Offset(ArcaneGame.arenaCenter.dx, ArcaneGame.arenaCenter.dy);
    canvas.drawCircle(
      center,
      360,
      Paint()
        ..color = const Color(0x2EF4D35E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );
    canvas.drawCircle(
      center,
      344,
      Paint()
        ..color = const Color(0x1AF4D35E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Diegetic compass chevrons on the central ring pointing to unclaimed shrines.
    for (final discovery in game.discoveries) {
      if (discovery.isRemoved) continue;
      final dir = Vector2(
        discovery.position.x - center.dx,
        discovery.position.y - center.dy,
      );
      if (dir.length2 == 0) continue;
      final ang = atan2(dir.y, dir.x);
      final markerPos = Offset(
        center.dx + cos(ang) * 360,
        center.dy + sin(ang) * 360,
      );
      final color = switch (discovery.type) {
        DiscoveryType.basicMagic => const Color(0xCC5CE1FF),
        DiscoveryType.strongerSword => const Color(0xCCF4D35E),
        DiscoveryType.barrier => const Color(0xCC6CD4FF),
        DiscoveryType.infernoBurst => const Color(0xCCFF6B35),
      };
      canvas.save();
      canvas.translate(markerPos.dx, markerPos.dy);
      canvas.rotate(ang);
      final path = Path()
        ..moveTo(14, 0)
        ..lineTo(-8, -9)
        ..lineTo(-4, 0)
        ..lineTo(-8, 9)
        ..close();
      canvas.drawPath(path, Paint()..color = color);
      canvas.restore();
    }

    // Arena boundary wall border
    canvas.drawRect(
      Rect.fromLTWH(8, 8, size.x - 16, size.y - 16),
      Paint()
        ..color = const Color(0xFF5D6478)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16,
    );
    canvas.drawRect(
      Rect.fromLTWH(16, 16, size.x - 32, size.y - 32),
      Paint()
        ..color = const Color(0xFF14101E)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4,
    );
  }
}

/// Floating damage, XP, and notification text.
class FloatingTextComponent extends PositionComponent
    with HasGameReference<ArcaneGame> {
  FloatingTextComponent({
    required Vector2 position,
    required this.text,
    required this.color,
    this.fontSize = 22,
    this.duration = 0.7,
    this.isDamageNumber = false,
  }) : super(position: position, priority: 30);

  final String text;
  final Color color;
  final double fontSize;
  final double duration;
  final bool isDamageNumber;
  final Paint _fadePaint = Paint();
  Paragraph? _paragraph;
  late double life = duration;
  bool get isExpired => life <= 0;

  Paragraph _buildParagraph() {
    final paragraph =
        ParagraphBuilder(
            ParagraphStyle(
              textAlign: TextAlign.center,
              fontSize: fontSize,
              fontWeight: FontWeight.w900,
            ),
          )
          ..pushStyle(
            TextStyle(
              color: color,
              shadows: [Shadow(blurRadius: 3, color: const Color(0xFF000000))],
            ),
          )
          ..addText(text);
    return paragraph.build()..layout(const ParagraphConstraints(width: 240));
  }

  @override
  void update(double dt) {
    super.update(dt);
    life -= dt;
    position.y -= 38 * dt;
  }

  @override
  void render(Canvas canvas) {
    final alpha = (life / duration).clamp(0.0, 1.0);
    if (alpha <= 0) return;
    _paragraph ??= _buildParagraph();
    _fadePaint.color = Color.fromARGB((alpha * 255).round(), 255, 255, 255);
    canvas.saveLayer(
      Rect.fromLTWH(-120, -14, 240, _paragraph!.height),
      _fadePaint,
    );
    canvas.drawParagraph(_paragraph!, const Offset(-120, -14));
    canvas.restore();
  }

  @override
  void onRemove() {
    _paragraph?.dispose();
    _paragraph = null;
    super.onRemove();
  }
}

/// Player warrior component with crisp pixel-art animations, auto-sword, and barrier visuals.
class PlayerComponent extends PositionComponent
    with HasGameReference<ArcaneGame> {
  PlayerComponent()
    : super(size: Vector2.all(64), anchor: Anchor.center, priority: 10);

  double swordAnimation = 0;
  double swordDirection = 0;

  bool facingRight = true;
  bool isMoving = false;
  final Vector2 aimDirection = Vector2(1, 0);
  double walkAnimTime = 0;
  double hurtFlashTimer = 0;

  double magicGlowTimer = 0;
  double infernoGlowTimer = 0;

  @override
  void update(double dt) {
    super.update(dt);
    hurtFlashTimer = max(0, hurtFlashTimer - dt);
    magicGlowTimer = max(0, magicGlowTimer - dt);
    infernoGlowTimer = max(0, infernoGlowTimer - dt);

    if (isMoving) {
      walkAnimTime += dt;
    } else {
      walkAnimTime = 0;
    }

    if (swordAnimation > 0) {
      swordAnimation -= dt;
      if (swordAnimation < 0) swordAnimation = 0;
    }
  }

  /// Moves the player using keyboard or touch joystick input.
  void updateMovement(
    Set<LogicalKeyboardKey> keys,
    Vector2 joystickInput,
    double speed,
    double dt,
  ) {
    var x = 0.0;
    var y = 0.0;
    if (keys.contains(LogicalKeyboardKey.keyA) ||
        keys.contains(LogicalKeyboardKey.arrowLeft)) {
      x -= 1;
    }
    if (keys.contains(LogicalKeyboardKey.keyD) ||
        keys.contains(LogicalKeyboardKey.arrowRight)) {
      x += 1;
    }
    if (keys.contains(LogicalKeyboardKey.keyW) ||
        keys.contains(LogicalKeyboardKey.arrowUp)) {
      y -= 1;
    }
    if (keys.contains(LogicalKeyboardKey.keyS) ||
        keys.contains(LogicalKeyboardKey.arrowDown)) {
      y += 1;
    }

    Vector2 move = Vector2(x, y);
    if (move.length2 > 0) {
      move.normalize();
    } else if (joystickInput.length2 > 0.01) {
      move = joystickInput.length > 1
          ? joystickInput.normalized()
          : joystickInput.clone();
    }

    if (move.length2 > 0) {
      isMoving = true;
      aimDirection.setFrom(move);
      if (swordAnimation <= 0) {
        if (move.x > 0.05) facingRight = true;
        if (move.x < -0.05) facingRight = false;
      }
      position += move * speed * dt;
      position.x = position.x.clamp(32, ArcaneGame.arenaSize.width - 32);
      position.y = position.y.clamp(32, ArcaneGame.arenaSize.height - 32);
    } else {
      isMoving = false;
    }
  }

  void beginSwordSwing(double direction) {
    swordDirection = direction;
    facingRight = cos(direction) >= 0;
    swordAnimation = game.weaponSystem
        .get(swordWeapon.id)!
        .stat('swingDuration');
  }

  @override
  void render(Canvas canvas) {
    // 1. Barrier dome underneath/around player
    _renderBarrier(canvas);

    // 2. Determine sprite frame (0 idle, 1-2 walk, 3 windup, 4 slash, 5 recovery)
    int frame = 0;
    final sword = game.weaponSystem.get(swordWeapon.id)!;
    final swingDuration = sword.stat('swingDuration');
    final activeEnd = swingDuration - sword.stat('activeDelay');
    final activeStart = activeEnd - sword.stat('activeDuration');
    if (swordAnimation > 0) {
      if (swordAnimation > activeEnd) {
        frame = 3; // windup
      } else if (swordAnimation > activeStart) {
        frame = 4; // active slash
      } else {
        frame = 5; // recovery
      }
    } else if (isMoving) {
      frame = ((walkAnimTime * 8).floor() % 2) + 1;
    }

    // 3. Draw player sprite (or crisp fallback if not loaded in unit tests)
    final frames = game.playerFrames;
    final paint = hurtFlashTimer > 0 ? _whiteFlashPaint : _pixelPaint;
    if (frames.isNotEmpty) {
      canvas.save();
      if (!facingRight) {
        canvas.scale(-1, 1);
      }
      frames[frame % frames.length].render(
        canvas,
        position: Vector2(-32, -32),
        size: Vector2.all(64),
        overridePaint: paint,
      );
      canvas.restore();
    } else if (game.playerSprite != null) {
      canvas.save();
      if (!facingRight) canvas.scale(-1, 1);
      game.playerSprite!.render(
        canvas,
        position: Vector2(-32, -32),
        size: Vector2.all(64),
        overridePaint: paint,
      );
      canvas.restore();
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: 44, height: 48),
          const Radius.circular(10),
        ),
        Paint()..color = const Color(0xFFBFA7FF),
      );
    }

    // 4. Cast glow on hand
    if (magicGlowTimer > 0) {
      final hx = facingRight ? 20.0 : -20.0;
      canvas.drawCircle(
        Offset(hx, 2),
        10,
        Paint()..color = const Color(0x885CE1FF),
      );
      canvas.drawCircle(
        Offset(hx, 2),
        5,
        Paint()..color = const Color(0xEEFFFFFF),
      );
    }
    if (infernoGlowTimer > 0) {
      final hx = facingRight ? 20.0 : -20.0;
      canvas.drawCircle(
        Offset(hx, -2),
        13,
        Paint()..color = const Color(0x99FF6B35),
      );
      canvas.drawCircle(
        Offset(hx, -2),
        6,
        Paint()..color = const Color(0xEEFFEE88),
      );
    }

    // 5. Crescent slash overlay sprite during active slash phase (0.20..0.10)
    if (swordAnimation > activeStart && swordAnimation <= activeEnd) {
      final slashFrames = game.slashFrames;
      if (slashFrames.isNotEmpty) {
        final slashFrame = swordAnimation > (activeStart + activeEnd) * 0.5
            ? 0
            : 1;
        final slashSize = sword.stat('reach') * 1.45;
        canvas.save();
        canvas.rotate(swordDirection);
        slashFrames[slashFrame % slashFrames.length].render(
          canvas,
          position: Vector2(-slashSize * 0.25, -slashSize * 0.5),
          size: Vector2.all(slashSize),
          overridePaint: _pixelPaint,
        );
        canvas.restore();
      } else {
        final arc = sword.stat('arcDegrees') * pi / 180;
        canvas.drawArc(
          Rect.fromCircle(center: Offset.zero, radius: sword.stat('reach')),
          swordDirection - arc / 2,
          arc,
          false,
          Paint()
            ..color = const Color(0xCCFFF4B8)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 10,
        );
      }
    }
  }

  void _renderBarrier(Canvas canvas) {
    if (!game.hasBarrier) return;

    // Shatter animation (0.3s, 4 frames)
    if (game.barrierShatterTimer > 0) {
      final t = 1.0 - (game.barrierShatterTimer / 0.3).clamp(0.0, 1.0);
      final frame = min(3, (t * 4).floor());
      final r = 160.0 + frame * 14.0;
      final alpha = (1.0 - t).clamp(0.0, 1.0);
      final shardPaint = Paint()
        ..color = Color.fromRGBO(140, 225, 255, alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5;
      for (var i = 0; i < 8; i++) {
        final a = i * (pi / 4) + frame * 0.12;
        canvas.drawArc(
          Rect.fromCircle(center: Offset.zero, radius: r),
          a,
          0.35,
          false,
          shardPaint,
        );
      }
      return;
    }

    // Respawn expanding ring (0.3s)
    if (game.barrierRespawnAnimTimer > 0) {
      final t = 1.0 - (game.barrierRespawnAnimTimer / 0.3).clamp(0.0, 1.0);
      final r = 48.0 + t * (160.0 - 48.0);
      canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..color = Color.fromRGBO(108, 212, 255, 0.9 - t * 0.3)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8,
      );
      return;
    }

    if (game.barrierBroken) return;

    final ratio = (game.barrierHealth / game.barrierMaxHealth).clamp(0.0, 1.0);
    // Flicker when below 25% health
    if (ratio < 0.25 && ((game.animClock * 16).floor().isOdd)) {
      return;
    }

    final shimmerFrame = (game.animClock * 8).floor() % 4;
    final flash = game.barrierHitFlash > 0;

    canvas.drawCircle(
      Offset.zero,
      160,
      Paint()
        ..color = flash
            ? const Color(0x44FFFFFF)
            : ratio < 0.25
            ? const Color(0x22E94F37)
            : const Color(0x1C5CE1FF),
    );
    canvas.drawCircle(
      Offset.zero,
      160,
      Paint()
        ..color = flash
            ? const Color(0xEEFFFFFF)
            : ratio < 0.25
            ? const Color(0xBBE94F37)
            : const Color(0x996CD4FF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = flash ? 7 : 5,
    );

    // 4-frame rotating shimmer highlights along the dome rim
    final shimmerPaint = Paint()
      ..color = flash ? const Color(0xFFFFFFFF) : const Color(0xCCCEF4FF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (var i = 0; i < 4; i++) {
      final start = shimmerFrame * (pi / 8) + i * (pi / 2);
      canvas.drawArc(
        Rect.fromCircle(center: Offset.zero, radius: 154),
        start,
        0.35,
        false,
        shimmerPaint,
      );
    }
  }
}

/// Pooled enemy component — activated and recycled without allocation during rounds.
class EnemyComponent extends PositionComponent
    with HasGameReference<ArcaneGame> {
  EnemyComponent()
    : super(position: Vector2.zero(), anchor: Anchor.center, priority: 8);

  bool active = false;
  bool isBoss = false;
  bool bossEnraged = false;
  String? bossName;
  BossDef? bossDefinition;
  String id = 'swarmer';
  double maxHealth = 15;
  double health = 15;
  double damage = 5;
  double moveSpeed = 240;
  int xpValue = 1;
  double hitRadius = 22;
  double touchTimer = 0;
  double casterTimer = 0;
  double flashTimer = 0;
  double animTime = 0;
  bool facingRight = true;
  final Vector2 _toPlayer = Vector2.zero();
  final Vector2 _renderOffset = Vector2.zero();
  final Vector2 separationSnapshot = Vector2.zero();
  final Vector2 separationOffset = Vector2.zero();
  int poolIndex = 0;

  double get touchDamage => damage;

  /// Reinitializes this pooled enemy for a new spawn.
  void activate({
    String? id,
    EnemyType? type,
    BossDef? bossDefinition,
    required Vector2 spawnPosition,
    required int round,
  }) {
    final selectedId = id ?? type?.name;
    final definition = enemyDefinitionsById[selectedId];
    if (definition == null) {
      throw ArgumentError.value(selectedId, 'id', 'Unknown enemy definition.');
    }
    this.id = selectedId!;
    this.bossDefinition = bossDefinition;
    isBoss = bossDefinition != null;
    bossEnraged = false;
    bossName = bossDefinition?.name;
    position.setFrom(spawnPosition);
    active = true;
    touchTimer = 0;
    casterTimer = 0;
    flashTimer = 0;
    animTime = 0;
    facingRight = true;

    maxHealth = definition.health;
    damage = definition.damage;
    moveSpeed = definition.speed;
    xpValue = definition.xp;
    hitRadius = definition.hitRadius;
    final roundHp = roundHealthMultiplier(round);
    final roundDmg = roundDamageMultiplier(round);
    final distFromCenter = position.distanceTo(
      Vector2(ArcaneGame.arenaCenter.dx, ArcaneGame.arenaCenter.dy),
    );
    final distScale = distanceScaleMultiplier(distFromCenter);
    maxHealth *= roundHp * distScale;
    damage *= roundDmg * distScale;
    if (bossDefinition case final boss?) {
      maxHealth *= boss.healthMultiplier;
      damage *= boss.damageMultiplier;
      hitRadius *= boss.hitRadiusMultiplier;
    }
    health = maxHealth;
    final frameSize =
        bossDefinition?.spriteTier.sourcePixels.toDouble() ??
        definition.frameWidth.toDouble();
    final sizeMultiplier = bossDefinition?.spriteScale ?? 1;
    size.setValues(
      frameSize * GameConfig.spriteScale * sizeMultiplier,
      frameSize * GameConfig.spriteScale * sizeMultiplier,
    );
  }

  void enrage() {
    if (!isBoss || bossEnraged) return;
    damage *= GameConfig.bossDamageMultiplier;
    bossEnraged = true;
  }

  void deactivate() {
    active = false;
  }

  @override
  void update(double dt) {
    if (!active) return;
    super.update(dt);
    touchTimer = max(0, touchTimer - dt);
    casterTimer += dt;
    flashTimer = max(0, flashTimer - dt);
    animTime += dt;

    _toPlayer
      ..setFrom(game.player.position)
      ..sub(position);
    final distance = _toPlayer.length;
    if (_toPlayer.x.abs() > 2) {
      facingRight = _toPlayer.x >= 0;
    }

    final definition = enemyDefinitionsById[id]!;
    if (definition.isRanged) {
      final minimumDistance = definition.keepDistanceMin!;
      final maximumDistance = definition.keepDistanceMax!;
      if (distance > maximumDistance && distance > 0) {
        position.addScaled(_toPlayer, moveSpeed * dt / distance);
      } else if (distance < minimumDistance && distance > 0) {
        position.addScaled(_toPlayer, -moveSpeed * dt / distance);
      }
      if (casterTimer >= definition.shotInterval!) {
        casterTimer = 0;
        final enemyBoltCount = game.projectiles
            .where((projectile) => projectile.type == ProjectileType.enemy)
            .length;
        if (distance > 0 &&
            distance <= definition.projectileRange! &&
            enemyBoltCount < GameBudgets.enemyProjectiles) {
          game.trySpawnProjectile(
            type: ProjectileType.enemy,
            start: position,
            direction: _toPlayer,
            damage: damage,
          );
        }
      }
    } else if (distance > 0) {
      position.addScaled(_toPlayer, moveSpeed * dt / distance);
    }

    game.applyEnemySeparation(this, dt);
    position.x = position.x.clamp(24, ArcaneGame.arenaSize.width - 24);
    position.y = position.y.clamp(24, ArcaneGame.arenaSize.height - 24);
  }

  /// Deals touch damage to the active barrier on a 0.8 s per-enemy cooldown.
  void tryTouchBarrier() {
    if (!active || game.qaInvulnerable || touchTimer > 0) return;
    touchTimer = 0.8;
    game.damageBarrier(touchDamage);
  }

  /// Deals touch damage to the player on a 0.8 s per-enemy cooldown.
  void tryTouchPlayer() {
    if (!active || !game.running || game.qaInvulnerable || touchTimer > 0) {
      return;
    }
    if (position.distanceTo(game.player.position) <= hitRadius + 24) {
      touchTimer = 0.8;
      final dealt = max(1.0, damage * (1 - game.damageReduction));
      game.playerHealth = max(0, game.playerHealth - dealt);
      game.player.hurtFlashTimer = 0.12;
      game.playSfx(GameSfx.playerHurt);
      if (game.playerHealth <= 0) {
        game.endRun();
      }
    }
  }

  /// Applies damage, knockback, white hit flash, floating text, and XP drop on death.
  void applyDamage(
    double amount,
    Vector2 knockbackDirection,
    double knockback,
  ) {
    if (!active) return;
    health -= amount;
    if (knockbackDirection.length2 > 0) {
      position.addScaled(knockbackDirection, knockback);
      position.x = position.x.clamp(24, ArcaneGame.arenaSize.width - 24);
      position.y = position.y.clamp(24, ArcaneGame.arenaSize.height - 24);
    }
    flashTimer = 0.1;
    game.addFloatingText(
      position,
      amount.round().toString(),
      const Color(0xFFFFFFFF),
      isDamageNumber: true,
    );
    if (health <= 0) {
      game.kills++;
      game.spawnXpGem(position.clone(), xpValue);
      deactivate();
      if (isBoss) game.bossDefeated(this);
    }
  }

  @override
  void render(Canvas canvas) {
    if (!active) return;
    final definition = enemyDefinitionsById[id]!;
    final boss = bossDefinition;
    final frames = boss == null
        ? game.enemyFrames[id] ?? const []
        : game.bossFrames[boss.id] ?? const [];
    final paint = flashTimer > 0 ? _whiteFlashPaint : _pixelPaint;
    final frameSize =
        boss?.spriteTier.sourcePixels.toDouble() ??
        definition.frameWidth.toDouble();
    final sizeMultiplier = boss?.spriteScale ?? 1;
    final drawWidth =
        frameSize * GameConfig.spriteScale * sizeMultiplier;
    final drawHeight =
        frameSize * GameConfig.spriteScale * sizeMultiplier;
    final halfWidth = drawWidth * 0.5;
    final halfHeight = drawHeight * 0.5;

    if (frames.isNotEmpty) {
      final idx = (animTime * 5).floor() % frames.length;
      canvas.save();
      if (!facingRight) canvas.scale(-1, 1);
      _renderOffset.setValues(-halfWidth, -halfHeight);
      frames[idx].render(
        canvas,
        position: _renderOffset,
        size: Vector2(drawWidth, drawHeight),
        overridePaint: paint,
      );
      canvas.restore();
    } else {
      final sprite = game.enemySprites[id];
      if (sprite != null) {
        canvas.save();
        if (!facingRight) canvas.scale(-1, 1);
        _renderOffset.setValues(-halfWidth, -halfHeight);
        sprite.render(
          canvas,
          position: _renderOffset,
          size: Vector2(drawWidth, drawHeight),
          overridePaint: paint,
        );
        canvas.restore();
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: drawWidth * 0.75,
              height: drawHeight * 0.75,
            ),
            const Radius.circular(10),
          ),
          Paint()
            ..color = flashTimer > 0
                ? const Color(0xFFFFFFFF)
                : definition.fallbackColor,
        );
      }
    }

    // Crisp health bar above damaged enemies
    if (health < maxHealth && maxHealth > 0) {
      final barWidth = max(12.0, drawWidth - 20);
      final topY = -halfHeight - 8;
      canvas.drawRect(
        Rect.fromLTWH(-barWidth / 2, topY, barWidth, 5),
        Paint()..color = const Color(0xCC14101E),
      );
      canvas.drawRect(
        Rect.fromLTWH(
          -barWidth / 2,
          topY,
          barWidth * (health / maxHealth).clamp(0.0, 1.0),
          5,
        ),
        Paint()..color = const Color(0xFFE94F37),
      );
    }
  }
}

enum ProjectileType { magic, inferno, enemy }

/// Projectile for Basic Magic bolts, Inferno fireballs, and Enemy caster bolts.
class ProjectileComponent extends PositionComponent
    with HasGameReference<ArcaneGame> {
  ProjectileComponent.magic({
    required Vector2 start,
    required Vector2 direction,
  }) : type = ProjectileType.magic,
       direction = direction.clone(),
       damage = 8,
       speed = 480,
       distanceRemaining = 480,
       target = null,
       super(
         position: start,
         size: Vector2.all(32),
         anchor: Anchor.center,
         priority: 12,
       );

  ProjectileComponent.inferno({
    required Vector2 start,
    required Vector2 direction,
    required Vector2 target,
  }) : type = ProjectileType.inferno,
       direction = direction.clone(),
       damage = 18,
       speed = 360,
       distanceRemaining = start.distanceTo(target),
       target = target.clone(),
       super(
         position: start,
         size: Vector2.all(40),
         anchor: Anchor.center,
         priority: 12,
       );

  ProjectileComponent.enemy({
    required Vector2 start,
    required Vector2 direction,
    required this.damage,
  }) : type = ProjectileType.enemy,
       direction = direction.clone(),
       speed = 360,
       distanceRemaining = 640,
       target = null,
       super(
         position: start,
         size: Vector2.all(28),
         anchor: Anchor.center,
         priority: 11,
       );

  ProjectileType type;
  final Vector2 direction;
  double damage;
  double speed;
  double distanceRemaining;
  double projectileRadius = 12;
  double explosionRadius = 120;
  double knockback = 24;
  String? sourceWeaponId;
  Set<String> damageTags = const {};
  final Vector2 sourcePosition = Vector2.zero();
  Vector2? target;
  bool exploded = false;
  bool active = true;
  double animTime = 0;
  final Vector2 _scratch = Vector2.zero();
  final Vector2 _renderOffset = Vector2.zero();
  final Vector2 _renderSize = Vector2.zero();

  void activate({
    required ProjectileType type,
    required Vector2 start,
    required Vector2 direction,
    Vector2? target,
    double damage = 0,
    double? speed,
    double? distance,
    double? projectileRadius,
    double? explosionRadius,
    double? knockback,
    String? sourceWeaponId,
    Set<String> damageTags = const {},
    Vector2? sourcePosition,
  }) {
    this.type = type;
    position.setFrom(start);
    this.direction.setFrom(direction);
    if (this.direction.length2 > 0) this.direction.normalize();
    if (type == ProjectileType.inferno) {
      (this.target ??= Vector2.zero()).setFrom(target!);
    } else {
      this.target = null;
    }

    switch (type) {
      case ProjectileType.magic:
        this.damage = damage > 0 ? damage : 8;
        this.speed = speed ?? 480;
        distanceRemaining = distance ?? 480;
      case ProjectileType.inferno:
        this.damage = damage > 0 ? damage : 18;
        this.speed = speed ?? 360;
        distanceRemaining = position.distanceTo(this.target!);
      case ProjectileType.enemy:
        this.damage = damage;
        this.speed = speed ?? 360;
        distanceRemaining = distance ?? 640;
    }
    this.projectileRadius = projectileRadius ?? 12;
    this.explosionRadius = explosionRadius ?? 120;
    this.knockback = knockback ?? 24;
    this.sourceWeaponId = sourceWeaponId;
    this.damageTags = damageTags;
    this.sourcePosition.setFrom(sourcePosition ?? start);
    size.setValues(
      switch (type) {
        ProjectileType.magic => 32,
        ProjectileType.inferno => 40,
        ProjectileType.enemy => 28,
      },
      switch (type) {
        ProjectileType.magic => 32,
        ProjectileType.inferno => 40,
        ProjectileType.enemy => 28,
      },
    );
    priority = type == ProjectileType.enemy ? 11 : 12;
    exploded = false;
    active = true;
    animTime = 0;
  }

  void deactivate() {
    active = false;
  }

  @override
  void update(double dt) {
    if (!active) return;
    super.update(dt);
    if (type == ProjectileType.enemy && !game.running) {
      game.releaseProjectile(this);
      return;
    }
    animTime += dt;

    if (type == ProjectileType.inferno && target != null) {
      _scratch
        ..setFrom(target!)
        ..sub(position);
      if (_scratch.length2 <= 0) _scratch.setFrom(direction);
      if (_scratch.length2 > 0) _scratch.normalize();
      position.addScaled(_scratch, speed * dt);
      distanceRemaining -= speed * dt;

      // Explode on arrival OR first enemy contact
      var contact = false;
      for (final enemy in game.enemies) {
        if (enemy.active &&
            position.distanceTo(enemy.position) <=
                projectileRadius + enemy.hitRadius) {
          contact = true;
          break;
        }
      }
      if (contact ||
          position.distanceTo(target!) < 18 ||
          distanceRemaining <= 0) {
        _explodeInferno();
        return;
      }
    } else {
      position.addScaled(direction, speed * dt);
      distanceRemaining -= speed * dt;
      if (distanceRemaining <= 0) {
        game.releaseProjectile(this);
        return;
      }
    }

    if (type == ProjectileType.enemy) {
      if (game.qaInvulnerable) {
        game.releaseProjectile(this);
        return;
      }
      if (game.hasBarrier &&
          !game.barrierBroken &&
          position.distanceTo(game.player.position) <= 160) {
        game.damageBarrier(damage);
        game.releaseProjectile(this);
        return;
      }
      if (position.distanceTo(game.player.position) <= 28) {
        final dealt = max(1.0, damage * (1 - game.damageReduction));
        game.playerHealth = max(0, game.playerHealth - dealt);
        game.player.hurtFlashTimer = 0.12;
        game.playSfx(GameSfx.playerHurt);
        game.releaseProjectile(this);
        if (game.playerHealth <= 0) game.endRun();
        return;
      }
    } else if (type == ProjectileType.magic) {
      for (final enemy in game.enemies) {
        if (enemy.active &&
            position.distanceTo(enemy.position) <=
                projectileRadius + enemy.hitRadius) {
          _scratch
            ..setFrom(enemy.position)
            ..sub(position);
          if (_scratch.length2 > 0) _scratch.normalize();
          game.damage.deal(
            DamageEvent(
              target: enemy,
              amount: damage,
              tags: damageTags,
              sourceWeaponId: sourceWeaponId ?? 'basic_magic',
              sourcePosition: sourcePosition,
              knockback: 8,
              knockbackDirection: _scratch.length2 > 0 ? _scratch : direction,
            ),
          );
          game.playSfx(GameSfx.magicHit);
          game.spawnImpactBurst(position);
          game.releaseProjectile(this);
          return;
        }
      }
    }
  }

  void _explodeInferno() {
    if (exploded) return;
    exploded = true;
    game.spawnInfernoExplosion(
      position,
      damage: damage,
      radius: explosionRadius,
      knockback: knockback,
      sourceWeaponId: sourceWeaponId ?? 'inferno_burst',
      damageTags: damageTags,
      sourcePosition: sourcePosition,
    );
    game.spawnScorchMark(position);
    game.releaseProjectile(this);
  }

  @override
  void render(Canvas canvas) {
    if (!active) return;
    final flightAngle = atan2(direction.y, direction.x);
    if (type == ProjectileType.inferno) {
      // Short fiery trail
      for (var i = 1; i <= 3; i++) {
        canvas.drawCircle(
          Offset(-direction.x * i * 10, -direction.y * i * 10),
          (10 - i * 2).toDouble(),
          Paint()..color = Color.fromRGBO(255, 130, 30, 0.35 - i * 0.08),
        );
      }
      final frames = game.infernoBoltFrames;
      if (frames.isNotEmpty) {
        final idx = (animTime * 16).floor() % frames.length;
        canvas.save();
        canvas.rotate(flightAngle);
        _renderOffset.setValues(-20, -20);
        _renderSize.setValues(40, 40);
        frames[idx].render(
          canvas,
          position: _renderOffset,
          size: _renderSize,
          overridePaint: _pixelPaint,
        );
        canvas.restore();
        return;
      }
      canvas.drawCircle(
        Offset.zero,
        16,
        Paint()..color = const Color(0xFFE85D04),
      );
    } else if (type == ProjectileType.enemy) {
      final frames = game.enemyBoltFrames;
      if (frames.isNotEmpty) {
        final idx = (animTime * 10).floor() % frames.length;
        _renderOffset.setValues(-14, -14);
        _renderSize.setValues(28, 28);
        frames[idx].render(
          canvas,
          position: _renderOffset,
          size: _renderSize,
          overridePaint: _pixelPaint,
        );
        return;
      }
      canvas.drawCircle(
        Offset.zero,
        10,
        Paint()..color = const Color(0xFFD7A8FF),
      );
    } else {
      // Short arcane trail
      for (var i = 1; i <= 3; i++) {
        canvas.drawCircle(
          Offset(-direction.x * i * 8, -direction.y * i * 8),
          (7 - i * 1.5),
          Paint()..color = Color.fromRGBO(92, 225, 255, 0.4 - i * 0.1),
        );
      }
      final frames = game.magicBoltFrames;
      if (frames.isNotEmpty) {
        final idx = (animTime * 16).floor() % frames.length;
        canvas.save();
        canvas.rotate(flightAngle);
        _renderOffset.setValues(-16, -16);
        _renderSize.setValues(32, 32);
        frames[idx].render(
          canvas,
          position: _renderOffset,
          size: _renderSize,
          overridePaint: _pixelPaint,
        );
        canvas.restore();
        return;
      }
      canvas.drawCircle(
        Offset.zero,
        12,
        Paint()..color = const Color(0xFF8EC5FF),
      );
    }
  }
}

/// 3-frame impact burst where a Basic Magic bolt hits.
class ImpactBurstComponent extends PositionComponent
    with HasGameReference<ArcaneGame> {
  ImpactBurstComponent()
    : super(position: Vector2.zero(), anchor: Anchor.center, priority: 14);

  double elapsed = 0;
  bool active = false;
  final Vector2 _renderOffset = Vector2.zero();
  final Vector2 _renderSize = Vector2.all(48);
  static const double duration = 0.15;

  void activate(Vector2 position) {
    this.position.setFrom(position);
    elapsed = 0;
    active = true;
  }

  void deactivate() {
    active = false;
  }

  @override
  void update(double dt) {
    if (!active) return;
    super.update(dt);
    elapsed += dt;
    if (elapsed >= duration) game.releaseImpactBurst(this);
  }

  @override
  void render(Canvas canvas) {
    if (!active) return;
    final frames = game.magicImpactFrames;
    if (frames.isNotEmpty) {
      final idx = min(frames.length - 1, ((elapsed / duration) * 3).floor());
      _renderOffset.setValues(-24, -24);
      frames[idx].render(
        canvas,
        position: _renderOffset,
        size: _renderSize,
        overridePaint: _pixelPaint,
      );
    }
  }
}

/// 6-frame Inferno Burst explosion over 0.3 s; applies damage on frame 2.
class InfernoExplosionComponent extends PositionComponent
    with HasGameReference<ArcaneGame> {
  InfernoExplosionComponent()
    : super(position: Vector2.zero(), anchor: Anchor.center, priority: 15);

  double elapsed = 0;
  static const double duration = 0.3;
  bool _damageApplied = false;
  bool active = false;
  double damage = 18;
  double radius = 120;
  double knockback = 24;
  String sourceWeaponId = 'inferno_burst';
  Set<String> damageTags = const {'arcane', 'fire', 'aoe'};
  final Vector2 sourcePosition = Vector2.zero();
  final Vector2 _scratch = Vector2.zero();
  final Vector2 _renderOffset = Vector2.zero();
  final Vector2 _renderSize = Vector2.all(240);

  void activate(
    Vector2 position, {
    double damage = 18,
    double radius = 120,
    double knockback = 24,
    String sourceWeaponId = 'inferno_burst',
    Set<String> damageTags = const {'arcane', 'fire', 'aoe'},
    Vector2? sourcePosition,
  }) {
    this.position.setFrom(position);
    elapsed = 0;
    _damageApplied = false;
    active = true;
    this.damage = damage;
    this.radius = radius;
    this.knockback = knockback;
    this.sourceWeaponId = sourceWeaponId;
    this.damageTags = damageTags;
    this.sourcePosition.setFrom(sourcePosition ?? position);
  }

  void deactivate() {
    active = false;
  }

  @override
  void update(double dt) {
    if (!active) return;
    super.update(dt);
    elapsed += dt;
    // Frame 2 begins at duration * (1/6) = 0.05 s
    if (!_damageApplied && elapsed >= 0.05) {
      _damageApplied = true;
      game.playSfx(GameSfx.infernoExplode);
      game.triggerShake(intensity: 10.0, duration: 0.22);
      for (final enemy in game.enemies) {
        if (!enemy.active) continue;
        _scratch
          ..setFrom(enemy.position)
          ..sub(position);
        if (_scratch.length <= radius + enemy.hitRadius) {
          if (_scratch.length2 > 0) {
            _scratch.normalize();
          } else {
            _scratch.setValues(1, 0);
          }
          game.damage.deal(
            DamageEvent(
              target: enemy,
              amount: damage,
              tags: damageTags,
              sourceWeaponId: sourceWeaponId,
              sourcePosition: sourcePosition,
              knockback: knockback,
              knockbackDirection: _scratch,
            ),
          );
        }
      }
    }
    if (elapsed >= duration) game.releaseInfernoExplosion(this);
  }

  @override
  void render(Canvas canvas) {
    if (!active) return;
    final frames = game.infernoExplosionFrames;
    if (frames.isNotEmpty) {
      final idx = min(frames.length - 1, ((elapsed / duration) * 6).floor());
      _renderOffset.setValues(-120, -120);
      frames[idx].render(
        canvas,
        position: _renderOffset,
        size: _renderSize,
        overridePaint: _pixelPaint,
      );
    } else {
      final alpha = (1.0 - elapsed / duration).clamp(0.0, 1.0);
      canvas.drawCircle(
        Offset.zero,
        radius,
        Paint()..color = Color.fromRGBO(255, 110, 20, alpha * 0.65),
      );
    }
  }
}

/// Charred ground decal left by Inferno Burst, fading over 1.0 s.
class ScorchMarkComponent extends PositionComponent
    with HasGameReference<ArcaneGame> {
  ScorchMarkComponent()
    : super(position: Vector2.zero(), anchor: Anchor.center, priority: -5);

  double life = 1.0;
  bool active = false;
  final Vector2 _renderOffset = Vector2.zero();
  final Vector2 _renderSize = Vector2.all(240);
  final Paint _scorchPaint = Paint()
    ..filterQuality = FilterQuality.none
    ..isAntiAlias = false;

  void activate(Vector2 position) {
    this.position.setFrom(position);
    life = 1.0;
    active = true;
  }

  void deactivate() {
    active = false;
  }

  @override
  void update(double dt) {
    if (!active) return;
    super.update(dt);
    life -= dt;
    if (life <= 0) game.releaseScorchMark(this);
  }

  @override
  void render(Canvas canvas) {
    if (!active) return;
    final alpha = life.clamp(0.0, 1.0);
    final sprite = game.scorchSprite;
    if (sprite != null) {
      _renderOffset.setValues(-120, -120);
      _scorchPaint.color = Color.fromRGBO(255, 255, 255, alpha);
      sprite.render(
        canvas,
        position: _renderOffset,
        size: _renderSize,
        overridePaint: _scorchPaint,
      );
    } else {
      canvas.drawCircle(
        Offset.zero,
        96,
        Paint()..color = Color.fromRGBO(22, 16, 18, alpha * 0.6),
      );
    }
  }
}

/// Collectible XP gem dropped by defeated monsters.
class XpGemComponent extends PositionComponent
    with HasGameReference<ArcaneGame> {
  XpGemComponent({required Vector2 position, required this.value})
    : super(
        position: position,
        size: Vector2.all(32),
        anchor: Anchor.center,
        priority: 5,
      );

  int value;

  void merge(XpGemComponent other) {
    value += other.value;
  }

  @override
  void render(Canvas canvas) {
    final bob = sin(game.animClock * 5 + position.x * 0.05) * 3;
    if (game.xpSprite != null) {
      game.xpSprite!.render(
        canvas,
        position: Vector2(-16, -16 + bob),
        size: Vector2.all(32),
        overridePaint: _pixelPaint,
      );
      return;
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(0, bob), width: 18, height: 18),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFF65D6FF),
    );
  }
}

/// Discoverable shrine placed in the arena that grants a permanent power for the run.
class DiscoveryComponent extends PositionComponent
    with HasGameReference<ArcaneGame> {
  DiscoveryComponent({
    required Vector2 position,
    required this.name,
    required this.type,
    required this.index,
  }) : super(
         position: position,
         size: Vector2.all(96),
         anchor: Anchor.center,
         priority: 6,
       );

  final String name;
  final DiscoveryType type;
  final int index;

  @override
  void render(Canvas canvas) {
    final pulse = 0.5 + 0.5 * sin(game.animClock * 3.5 + index);
    final auraColor = switch (type) {
      DiscoveryType.basicMagic => Color.fromRGBO(
        92,
        225,
        255,
        0.28 + pulse * 0.2,
      ),
      DiscoveryType.strongerSword => Color.fromRGBO(
        244,
        211,
        94,
        0.28 + pulse * 0.2,
      ),
      DiscoveryType.barrier => Color.fromRGBO(
        108,
        212,
        255,
        0.28 + pulse * 0.2,
      ),
      DiscoveryType.infernoBurst => Color.fromRGBO(
        255,
        107,
        53,
        0.28 + pulse * 0.2,
      ),
    };

    canvas.drawCircle(
      Offset.zero,
      54 + pulse * 6,
      Paint()
        ..color = auraColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );

    final shrineFrames = game.shrineFrames;
    if (shrineFrames.isNotEmpty) {
      shrineFrames[index % shrineFrames.length].render(
        canvas,
        position: Vector2(-48, -48),
        size: Vector2.all(96),
        overridePaint: _pixelPaint,
      );
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-28, -28, 56, 56),
          const Radius.circular(12),
        ),
        Paint()..color = const Color(0xFFF4D35E),
      );
    }

    _nameParagraph ??= _buildNameParagraph();
    canvas.drawParagraph(_nameParagraph!, const Offset(-90, 52));
  }

  Paragraph? _nameParagraph;

  Paragraph _buildNameParagraph() {
    final paragraph =
        ParagraphBuilder(
            ParagraphStyle(
              textAlign: TextAlign.center,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          )
          ..pushStyle(
            TextStyle(
              color: const Color(0xFFF4F1FF),
              shadows: const [Shadow(blurRadius: 4, color: Color(0xFF000000))],
            ),
          )
          ..addText(name.toUpperCase());
    return paragraph.build()..layout(const ParagraphConstraints(width: 180));
  }

  @override
  void onRemove() {
    _nameParagraph?.dispose();
    _nameParagraph = null;
    super.onRemove();
  }
}
