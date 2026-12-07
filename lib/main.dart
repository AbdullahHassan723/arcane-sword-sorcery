import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show debugPrint, kIsWeb;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app_exit.dart' as app_exit;
import 'game/arcane_game.dart';
import 'game/audio_service.dart';
import 'game/game_config.dart';
import 'game/game_models.dart';
import 'game/game_persistence.dart';
import 'game/game_providers.dart';

part 'ui/menu_overlays.dart';
part 'ui/hud_overlay.dart';
part 'ui/settings_overlay.dart';
part 'ui/run_overlays.dart';
part 'ui/debug_overlay.dart';
part 'ui/qa_tools_overlay.dart';

void main() {
  runApp(const ArcaneApp());
}

class ArcaneApp extends StatelessWidget {
  const ArcaneApp({super.key, this.audioService});

  final AudioService? audioService;

  @override
  Widget build(BuildContext context) {
    return ProviderScope(
      overrides: [audioServiceProvider.overrideWithValue(audioService)],
      child: MaterialApp(
        title: 'Arcane Sword & Sorcery',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          brightness: Brightness.dark,
          scaffoldBackgroundColor: const Color(0xFF10101C),
          fontFamily: 'Roboto',
        ),
        home: const _GameShell(),
      ),
    );
  }
}

class _GameShell extends ConsumerWidget {
  const _GameShell();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final game = ref.watch(arcaneGameProvider);
    return Scaffold(
      body: GameWidget(
        game: game,
        overlayBuilderMap: {
          GameOverlays.menu: (_, _) => const _MenuOverlay(),
          GameOverlays.hud: (_, _) => const _HudOverlay(),
          GameOverlays.pause: (_, _) => const _PauseOverlay(),
          GameOverlays.upgrade: (_, _) => const _UpgradeOverlay(),
          GameOverlays.gameOver: (_, _) => const _GameOverOverlay(),
          GameOverlays.settings: (_, _) => const _SettingsOverlay(),
          GameOverlays.roundBanner: (_, _) => const _RoundBanner(),
          GameOverlays.debug: (_, _) => const _DebugOverlay(),
          if (GameConfig.qaToolsEnabled)
            GameOverlays.qaTools: (_, _) => const _QaToolsOverlay(),
        },
        initialActiveOverlays: const [GameOverlays.menu],
      ),
    );
  }
}
