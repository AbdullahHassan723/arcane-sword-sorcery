part of '../main.dart';

class _DebugOverlay extends ConsumerWidget {
  const _DebugOverlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = ref.watch(hudStateProvider);
    return Positioned(
      top: 8,
      left: 8,
      right: 8,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xDD10101C),
            border: Border.all(color: const Color(0xFF6CD4FF)),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: DefaultTextStyle(
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontFeatures: [FontFeature.tabularFigures()],
                fontWeight: FontWeight.w700,
              ),
              child: Wrap(
                spacing: 10,
                runSpacing: 4,
                children: [
                  Text('FPS ${hud.fps.toStringAsFixed(1)}'),
                  Text('ENEMIES ${hud.activeEnemyCount}'),
                  Text('PROJECTILES ${hud.activeProjectileCount}'),
                  Text('GEMS ${hud.activeGemCount}'),
                  Text('TEXT ${hud.floatingTextCount}'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
