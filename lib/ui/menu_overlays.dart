part of '../main.dart';

String _formatTime(int totalSeconds) {
  final mins = totalSeconds ~/ 60;
  final secs = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$mins:$secs';
}

class _MenuOverlay extends ConsumerWidget {
  const _MenuOverlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = ref.watch(hudStateProvider);
    final game = ref.read(arcaneGameProvider);

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF31255C), Color(0xFF1A1633), Color(0xFF10101C)],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'ARCANE SWORD',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFFF4D35E),
                  fontSize: 52,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 4,
                  shadows: [Shadow(blurRadius: 12, color: Colors.black)],
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                '& SORCERY',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFFE8E8FF),
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 10,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Survive 15 rounds • Defeat bosses • Seek ancient shrines',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFFB4B0D8), fontSize: 14),
              ),
              const SizedBox(height: 48),
              ElevatedButton(
                onPressed: () => game.startRun(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF4D35E),
                  foregroundColor: const Color(0xFF161627),
                  minimumSize: const Size(280, 62),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'BEGIN 15-ROUND RUN',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                ),
              ),
              if (hud.endlessUnlocked) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => game.startRun(endless: true),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFF4D35E),
                    side: const BorderSide(color: Color(0xFFF4D35E)),
                    minimumSize: const Size(280, 52),
                  ),
                  child: const Text(
                    'ENDLESS MODE',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => game.overlays.add(GameOverlays.settings),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFE8E8FF),
                  side: const BorderSide(color: Color(0xFF8D86C9)),
                  minimumSize: const Size(280, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'SETTINGS',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              if (!kIsWeb) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: app_exit.quitApplication,
                  child: const Text('QUIT GAME'),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'High score: ${hud.highScore}  •  Best kills: ${hud.bestKills}  •  Best time: ${_formatTime(hud.bestTimeSeconds)}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFCCCCDD), fontSize: 15),
              ),
              const SizedBox(height: 8),
              const Text(
                'VERSION 2.0.0-alpha.1',
                style: TextStyle(color: Color(0xFF8F8CA8), fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
