part of '../main.dart';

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
          final debugHudOffset = hud.debugVisible ? 60.0 : 0.0;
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
                hud.endlessMode
                    ? 'ROUND ${hud.round} • ENDLESS'
                    : 'ROUND ${hud.round}/${GameConfig.maxRounds}',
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
              AnimatedPositioned(
                key: const ValueKey('hud-top-group'),
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
                top: 18 + debugHudOffset,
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
                  top: (isWide ? 105 : 205) + debugHudOffset,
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
              if (hud.isBossRound)
                Positioned(
                  top: (isWide ? 118 : 252) + debugHudOffset,
                  left: 18,
                  right: 18,
                  child: _BossStatus(hud: hud),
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

class _BossStatus extends StatelessWidget {
  const _BossStatus({required this.hud});

  final HudState hud;

  @override
  Widget build(BuildContext context) {
    final healthPercent = hud.bossMaxHealth > 0
        ? (hud.bossHealth / hud.bossMaxHealth).clamp(0.0, 1.0)
        : 0.0;
    final label =
        hud.bossName ??
        (hud.bossEnrageRemaining > 0 ? 'BOSS APPROACHING' : 'BOSS ROUND');
    final status = hud.bossEnraged
        ? 'ENRAGED'
        : hud.bossName == null
        ? 'AWAITING BOSS'
        : 'ENRAGES IN ${hud.bossEnrageRemaining.ceil()}s';

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.clamp(0.0, 420.0);
        return Center(
          child: SizedBox(
            width: width,
            child: Column(
              children: [
                Text(
                  '$label  •  $status',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Color(0xFFFF9E91),
                    fontWeight: FontWeight.w900,
                    shadows: [Shadow(blurRadius: 4, color: Colors.black)],
                  ),
                ),
                if (hud.bossName != null) ...[
                  const SizedBox(height: 4),
                  _Bar(
                    width: width,
                    height: 18,
                    value: healthPercent,
                    color: hud.bossEnraged
                        ? const Color(0xFFFF3B30)
                        : const Color(0xFFB13A52),
                    label:
                        '${hud.bossHealth.ceil()} / ${hud.bossMaxHealth.ceil()}',
                  ),
                ],
              ],
            ),
          ),
        );
      },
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
