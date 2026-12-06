import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'arcane_game.dart';
import 'audio_service.dart';
import 'game_models.dart';

/// Optional audio service override, primarily for widget tests.
final audioServiceProvider = Provider<AudioService?>((ref) => null);

/// Riverpod notifier holding the latest UI snapshot from [ArcaneGame].
class HudStateNotifier extends Notifier<HudState> {
  @override
  HudState build() => const HudState();

  /// Replaces the current UI snapshot with [next].
  void updateState(HudState next) {
    state = next;
  }
}

/// Shared UI state provider watched by Flutter overlays (menu, HUD, pause, etc.).
final hudStateProvider = NotifierProvider<HudStateNotifier, HudState>(
  HudStateNotifier.new,
);

/// Shared [ArcaneGame] instance provider.
final arcaneGameProvider = Provider<ArcaneGame>((ref) {
  final game = ArcaneGame(
    audioService: ref.watch(audioServiceProvider),
    onStateChanged: (snapshot) {
      void apply() {
        if (ref.mounted) {
          ref.read(hudStateProvider.notifier).updateState(snapshot);
        }
      }

      final phase = SchedulerBinding.instance.schedulerPhase;
      if (phase == SchedulerPhase.persistentCallbacks ||
          phase == SchedulerPhase.midFrameMicrotasks) {
        Future.microtask(apply);
      } else {
        apply();
      }
    },
  );
  return game;
});
