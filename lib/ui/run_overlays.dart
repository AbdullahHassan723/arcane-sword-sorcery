part of '../main.dart';

class _RoundBanner extends ConsumerWidget {
  const _RoundBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = ref.watch(hudStateProvider);

    return IgnorePointer(
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 20),
          decoration: BoxDecoration(
            color: const Color(0xDD10101C),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFF4D35E), width: 3),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                hud.isBossRound
                    ? 'BOSS ROUND ${hud.round}'
                    : 'ROUND ${hud.round}',
                style: const TextStyle(
                  color: Color(0xFFF4D35E),
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 3,
                ),
              ),
              if (hud.breatherRemaining > 0)
                Text(
                  hud.isBossRound
                      ? 'BREATHER — ${hud.bossName ?? 'BOSS'} APPROACHES'
                      : 'BREATHER — NEW WAVE INCOMING',
                  textAlign: TextAlign.center,
                  style: const TextStyle(letterSpacing: 3, fontSize: 14),
                )
              else
                Text(
                  hud.isBossRound
                      ? 'DEFEAT ${hud.bossName ?? 'THE BOSS'}'
                      : 'HOLD THE ARENA',
                  textAlign: TextAlign.center,
                  style: const TextStyle(letterSpacing: 4, fontSize: 14),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar({
    required this.width,
    required this.height,
    required this.value,
    required this.color,
    required this.label,
  });

  final double width;
  final double height;
  final double value;
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: const Color(0xCC2A2A40),
              borderRadius: BorderRadius.circular(height),
              border: Border.all(color: Colors.white54),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: value,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(height),
                ),
              ),
            ),
          ),
          Center(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                height: 1,
                fontWeight: FontWeight.w800,
                shadows: [Shadow(blurRadius: 2, color: Colors.black)],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PauseOverlay extends ConsumerWidget {
  const _PauseOverlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final game = ref.read(arcaneGameProvider);

    return Container(
      color: const Color(0xAA000000),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'PAUSED',
              style: TextStyle(
                fontSize: 44,
                fontWeight: FontWeight.w900,
                letterSpacing: 4,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: game.togglePause,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF4D35E),
                foregroundColor: const Color(0xFF161627),
                minimumSize: const Size(220, 50),
              ),
              child: const Text(
                'RESUME',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => game.overlays.add(GameOverlays.settings),
              style: OutlinedButton.styleFrom(minimumSize: const Size(220, 46)),
              child: const Text('SETTINGS'),
            ),
            if (GameConfig.qaToolsEnabled) ...[
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: game.openQaTools,
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF6CD4FF),
                  side: const BorderSide(color: Color(0xFF6CD4FF)),
                  minimumSize: const Size(220, 46),
                ),
                child: const Text('QA TOOLS'),
              ),
            ],
            const SizedBox(height: 12),
            TextButton(onPressed: game.endRun, child: const Text('QUIT RUN')),
          ],
        ),
      ),
    );
  }
}

class _UpgradeOverlay extends ConsumerWidget {
  const _UpgradeOverlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = ref.watch(hudStateProvider);
    final game = ref.read(arcaneGameProvider);

    return Container(
      color: const Color(0xDD10101C),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'LEVEL ${hud.level} — CHOOSE AN UPGRADE',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0xFFF4D35E),
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Click a card or press 1, 2, or 3',
                style: TextStyle(color: Color(0xFFB4B0D8), fontSize: 13),
              ),
              const SizedBox(height: 24),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                alignment: WrapAlignment.center,
                children: [
                  for (var i = 0; i < hud.offeredUpgrades.length; i++)
                    _UpgradeCard(
                      index: i + 1,
                      upgrade: hud.offeredUpgrades[i],
                      currentLevel:
                          hud.upgradeLevels[hud.offeredUpgrades[i].id] ?? 0,
                      onSelect: () =>
                          game.chooseUpgrade(hud.offeredUpgrades[i]),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UpgradeCard extends StatelessWidget {
  const _UpgradeCard({
    required this.index,
    required this.upgrade,
    required this.currentLevel,
    required this.onSelect,
  });

  final int index;
  final Upgrade upgrade;
  final int currentLevel;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 230,
      height: 185,
      child: ElevatedButton(
        onPressed: onSelect,
        style: ElevatedButton.styleFrom(
          backgroundColor: const Color(0xFF292946),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: Color(0xFF8D86C9), width: 2),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '[$index]  LV ${currentLevel + 1}/${upgrade.maxLevel}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFFF4D35E),
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                upgrade.name,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                upgrade.description,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Color(0xFFE5E5F5)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GameOverOverlay extends ConsumerWidget {
  const _GameOverOverlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = ref.watch(hudStateProvider);
    final game = ref.read(arcaneGameProvider);

    return Container(
      color: const Color(0xEE10101C),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              hud.won ? 'VICTORY' : 'RUN ENDED',
              style: TextStyle(
                color: hud.won
                    ? const Color(0xFFF4D35E)
                    : const Color(0xFFE94F37),
                fontSize: 48,
                fontWeight: FontWeight.w900,
                letterSpacing: 3,
              ),
            ),
            const SizedBox(height: 24),
            if (hud.practiceRun)
              const Text(
                'PRACTICE RUN • RESULTS NOT SAVED',
                style: TextStyle(
                  color: Color(0xFFFF9E91),
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
            if (hud.practiceRun) const SizedBox(height: 8),
            Text(
              'Score ${hud.runScore}',
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: Color(0xFFF4D35E),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Time ${_formatTime(hud.elapsedSeconds)}  •  Kills ${hud.kills}  •  Level ${hud.level}',
              style: const TextStyle(fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              'Gold ${hud.goldEarned}  •  Bosses ${hud.bossesDefeated}  •  '
              'Class ${hud.className}  •  Arena ${hud.arenaName}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: Color(0xFFCCCCDD)),
            ),
            Text(
              'Relics: ${hud.relicsHeld.isEmpty ? 'None' : hud.relicsHeld.join(', ')}',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 14, color: Color(0xFFCCCCDD)),
            ),
            const SizedBox(height: 12),
            Text(
              'Best: ${hud.highScore} pts • ${hud.bestKills} kills • ${_formatTime(hud.bestTimeSeconds)}',
              style: const TextStyle(fontSize: 15, color: Color(0xFFCCCCDD)),
            ),
            if (game.persistenceError != null) ...[
              const SizedBox(height: 8),
              Text(
                game.persistenceError!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFFF9E91), fontSize: 13),
              ),
            ],
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: () => game.startRun(),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF4D35E),
                foregroundColor: const Color(0xFF161627),
                minimumSize: const Size(220, 52),
              ),
              child: const Text(
                'PLAY AGAIN',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: game.returnToMenu,
              child: const Text('MAIN MENU'),
            ),
          ],
        ),
      ),
    );
  }
}
