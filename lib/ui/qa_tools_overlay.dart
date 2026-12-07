part of '../main.dart';

class _QaToolsOverlay extends ConsumerWidget {
  const _QaToolsOverlay();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hud = ref.watch(hudStateProvider);
    final game = ref.read(arcaneGameProvider);

    return Container(
      color: const Color(0xF210101C),
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'QA TOOLS',
                    style: TextStyle(
                      color: Color(0xFF6CD4FF),
                      fontSize: 34,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 3,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'PRACTICE RUN — score and progression will not be saved.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFFFF9E91)),
                  ),
                  const SizedBox(height: 16),
                  Material(
                    color: Colors.transparent,
                    child: SwitchListTile(
                      title: const Text('Invulnerability'),
                      value: hud.qaInvulnerable,
                      activeThumbColor: const Color(0xFF6CD4FF),
                      onChanged: game.setQaInvulnerable,
                    ),
                  ),
                  Material(
                    color: Colors.transparent,
                    child: SwitchListTile(
                      title: const Text('3× game speed'),
                      value: hud.qaFastForward,
                      activeThumbColor: const Color(0xFF6CD4FF),
                      onChanged: game.setQaFastForward,
                    ),
                  ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _QaActionButton(label: 'HEAL', onPressed: game.qaHeal),
                      _QaActionButton(
                        label: 'GRANT 100 XP',
                        onPressed: () => game.qaGrantXp(100),
                      ),
                      _QaActionButton(
                        label: 'BASIC MAGIC',
                        onPressed: () => game.qaGrantWeapon(magicWeapon.id),
                      ),
                      _QaActionButton(
                        label: 'INFERNO BURST',
                        onPressed: () => game.qaGrantWeapon(infernoWeapon.id),
                      ),
                      for (final weapon in weaponDefinitions)
                        _QaActionButton(
                          label: 'LEVEL ${weapon.name.toUpperCase()}',
                          onPressed: () {
                            final leveled = game.qaLevelUpWeapon(weapon.id);
                            if (!leveled) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Grant ${weapon.name} first or it is already level 5.',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      for (final enemy in enemyDefinitions)
                        _QaActionButton(
                          label: 'SPAWN ${enemy.id.toUpperCase()}',
                          onPressed: () {
                            final spawned = game.qaSpawnEnemy(enemy.id);
                            if (!spawned) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Enemy capacity is full; clear some enemies first.',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      _QaActionButton(
                        label: 'CLEAR NORMAL ENEMIES',
                        onPressed: game.qaClearNormalEnemies,
                      ),
                      _QaActionButton(
                        label: 'SPAWN BOSS (CLEAR WAVE)',
                        onPressed: game.qaSpawnNextBoss,
                      ),
                      _QaActionButton(
                        label: 'ADVANCE ROUND',
                        onPressed: () {
                          if (!game.qaAdvanceRound()) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Already at the final standard round.',
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Granting XP resumes gameplay to show the normal upgrade offer. '
                    'Spawning a boss clears the current wave.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFFB4B0D8), fontSize: 12),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      OutlinedButton(
                        onPressed: game.closeQaTools,
                        child: const Text('BACK TO PAUSE'),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: game.togglePause,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFF4D35E),
                          foregroundColor: const Color(0xFF161627),
                        ),
                        child: const Text('RESUME'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _QaActionButton extends StatelessWidget {
  const _QaActionButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(onPressed: onPressed, child: Text(label));
  }
}
