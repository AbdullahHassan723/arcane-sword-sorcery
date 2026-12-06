import 'package:flame/game.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_exit.dart' as app_exit;
import 'game/arcane_game.dart';
import 'game/audio_service.dart';
import 'game/game_models.dart';
import 'game/game_providers.dart';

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
        },
        initialActiveOverlays: const [GameOverlays.menu],
      ),
    );
  }
}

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
                'Survive 10 rounds • Seek ancient shrines • Auto-attacks active',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFFB4B0D8), fontSize: 14),
              ),
              const SizedBox(height: 48),
              ElevatedButton(
                onPressed: game.startRun,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF4D35E),
                  foregroundColor: const Color(0xFF161627),
                  minimumSize: const Size(280, 62),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                child: const Text(
                  'BEGIN RUN',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                ),
              ),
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
              const SizedBox(height: 28),
              Text(
                'High score: ${hud.highScore}  •  Best kills: ${hud.bestKills}  •  Best time: ${_formatTime(hud.bestTimeSeconds)}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0xFFCCCCDD), fontSize: 15),
              ),
              const SizedBox(height: 10),
              const Text(
                'VERSION 1.0.0',
                style: TextStyle(color: Color(0xFF8D86C9), fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HudOverlay extends ConsumerWidget {
  const _HudOverlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = ref.watch(hudStateProvider);
    final game = ref.read(arcaneGameProvider);

    final xpPercent = hud.xpForNextLevel > 0
        ? (hud.xp / hud.xpForNextLevel).clamp(0.0, 1.0)
        : 0.0;
    final healthPercent = hud.playerMaxHealth > 0
        ? (hud.playerHealth / hud.playerMaxHealth).clamp(0.0, 1.0)
        : 0.0;

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 700;
          final barWidth = (constraints.maxWidth - 36).clamp(0.0, 310.0);
          final vitals = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _Bar(
                width: barWidth,
                height: 20,
                value: healthPercent,
                color: const Color(0xFFE94F37),
                label:
                    'HP ${hud.playerHealth.ceil()} / ${hud.playerMaxHealth.round()}',
              ),
              const SizedBox(height: 8),
              _Bar(
                width: barWidth,
                height: 15,
                value: xpPercent,
                color: const Color(0xFF6CD4FF),
                label: 'LEVEL ${hud.level}  (${hud.xp}/${hud.xpForNextLevel})',
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (hud.hasMagic)
                    const _PowerChip(label: 'MAGIC', color: Color(0xFF5CE1FF)),
                  if (hud.hasStrongerSword)
                    const _PowerChip(
                      label: 'GREATBLADE',
                      color: Color(0xFFF4D35E),
                    ),
                  if (hud.hasBarrier)
                    _PowerChip(
                      label: hud.barrierBroken
                          ? 'BARRIER ${hud.barrierRespawnTimer.ceil()}s'
                          : 'BARRIER ${hud.barrierHealth.ceil()}',
                      color: hud.barrierBroken
                          ? const Color(0xFF7D8597)
                          : const Color(0xFF6CD4FF),
                    ),
                  if (hud.hasInferno)
                    const _PowerChip(
                      label: 'INFERNO',
                      color: Color(0xFFFF6B35),
                    ),
                ],
              ),
            ],
          );
          final counters = Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'ROUND ${hud.round}/10',
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  shadows: [Shadow(blurRadius: 6, color: Colors.black)],
                ),
              ),
              Text(
                'TIME ${_formatTime(hud.roundTimeRemaining)}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                ),
              ),
              Text(
                'KILLS ${hud.kills}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                ),
              ),
              Text(
                'SCORE ${hud.runScore}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFF4D35E),
                  shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                ),
              ),
            ],
          );

          return Stack(
            children: [
              Positioned(
                top: 18,
                left: 18,
                right: 18,
                child: isWide
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: vitals),
                          counters,
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          vitals,
                          Align(
                            alignment: Alignment.centerRight,
                            child: counters,
                          ),
                        ],
                      ),
              ),
              if (hud.discoveryBannerText != null)
                Positioned(
                  top: isWide ? 105 : 205,
                  left: 0,
                  right: 0,
                  child: IgnorePointer(
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xDD1A1633),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: const Color(0xFFF4D35E),
                            width: 2,
                          ),
                        ),
                        child: Text(
                          hud.discoveryBannerText!,
                          style: const TextStyle(
                            color: Color(0xFFF4D35E),
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                right: 18,
                bottom: 18,
                child: IconButton(
                  onPressed: game.togglePause,
                  tooltip: 'Pause (Esc / P)',
                  icon: const Icon(Icons.pause),
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xBB161627),
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
              if (hud.touchControlsEnabled)
                Positioned(left: 24, bottom: 24, child: _Joystick(game: game)),
            ],
          );
        },
      ),
    );
  }
}

class _PowerChip extends StatelessWidget {
  const _PowerChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xCC161627),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color, width: 1.5),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _Joystick extends StatefulWidget {
  const _Joystick({required this.game});
  final ArcaneGame game;

  @override
  State<_Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<_Joystick> {
  Offset knob = Offset.zero;
  static const radius = 74.0;
  static const knobRadius = 34.0;

  void _update(Offset localPosition) {
    var offset = localPosition - const Offset(radius, radius);
    if (offset.distance > radius - knobRadius) {
      offset = Offset.fromDirection(offset.direction, radius - knobRadius);
    }
    setState(() => knob = offset);
    widget.game.joystickInput.setValues(
      offset.dx / (radius - knobRadius),
      offset.dy / (radius - knobRadius),
    );
  }

  void _reset() {
    setState(() => knob = Offset.zero);
    widget.game.joystickInput.setZero();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onPanStart: (details) => _update(details.localPosition),
      onPanUpdate: (details) => _update(details.localPosition),
      onPanEnd: (_) => _reset(),
      onPanCancel: _reset,
      child: Container(
        width: radius * 2,
        height: radius * 2,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0x66000000),
          border: Border.all(color: const Color(0x88FFFFFF), width: 3),
        ),
        child: Transform.translate(
          offset: knob,
          child: Center(
            child: Container(
              width: knobRadius * 2,
              height: knobRadius * 2,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Color(0xAAE8E8FF),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsOverlay extends ConsumerWidget {
  const _SettingsOverlay();

  Future<void> _save(ArcaneGame game) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('master_volume', game.masterVolume);
    await prefs.setBool('touch_controls_enabled', game.touchControlsEnabled);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = ref.watch(hudStateProvider);
    final game = ref.read(arcaneGameProvider);

    return Container(
      color: const Color(0xEE10101C),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'SETTINGS',
                  style: TextStyle(
                    fontSize: 38,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFFF4D35E),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Master Volume: ${(hud.masterVolume * 100).round()}%',
                  style: const TextStyle(fontSize: 16),
                ),
                Slider(
                  value: hud.masterVolume,
                  activeColor: const Color(0xFFF4D35E),
                  onChanged: (value) {
                    game.masterVolume = value;
                    game.refreshUi();
                  },
                ),
                SwitchListTile(
                  title: const Text('On-screen virtual joystick'),
                  subtitle: const Text(
                    'Always supports WASD & Arrow keys on desktop',
                  ),
                  value: hud.touchControlsEnabled,
                  activeThumbColor: const Color(0xFFF4D35E),
                  onChanged: (value) {
                    game.touchControlsEnabled = value;
                    game.refreshUi();
                  },
                ),
                const SizedBox(height: 12),
                const Text(
                  'Controls: WASD / Arrow Keys to move • Esc / P to pause',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFB4B0D8), fontSize: 13),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () async {
                    await _save(game);
                    game.overlays.remove(GameOverlays.settings);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF4D35E),
                    foregroundColor: const Color(0xFF161627),
                    minimumSize: const Size(200, 48),
                  ),
                  child: const Text(
                    'SAVE & CLOSE',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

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
                'ROUND ${hud.round}',
                style: const TextStyle(
                  color: Color(0xFFF4D35E),
                  fontSize: 44,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 3,
                ),
              ),
              if (hud.breatherRemaining > 0)
                const Text(
                  'BREATHER — NEW WAVE INCOMING',
                  style: TextStyle(letterSpacing: 3, fontSize: 14),
                )
              else
                const Text(
                  'HOLD THE ARENA',
                  style: TextStyle(letterSpacing: 4, fontSize: 14),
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
            const SizedBox(height: 12),
            Text(
              'Best: ${hud.highScore} pts • ${hud.bestKills} kills • ${_formatTime(hud.bestTimeSeconds)}',
              style: const TextStyle(fontSize: 15, color: Color(0xFFCCCCDD)),
            ),
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: game.startRun,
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
