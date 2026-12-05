import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';

/// Root of the game. Everything is laid out for a fixed 1920x1080 view,
/// which Flame scales to fit any window or screen.
class ArcaneGame extends FlameGame {
  ArcaneGame()
    : super(
        camera: CameraComponent.withFixedResolution(width: 1920, height: 1080),
      );

  @override
  Color backgroundColor() => const Color(0xFF1B1B2F);

  @override
  Future<void> onLoad() async {
    // Placeholder: a square in the middle of the 1920x1080 view.
    world.add(
      RectangleComponent(
        position: Vector2(960, 540),
        size: Vector2.all(64),
        anchor: Anchor.center,
        paint: Paint()..color = const Color(0xFFE53935),
      ),
    );
  }
}
