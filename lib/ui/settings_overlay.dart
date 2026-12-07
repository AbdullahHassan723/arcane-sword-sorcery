part of '../main.dart';

class _SettingsOverlay extends ConsumerWidget {
  const _SettingsOverlay();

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
                Material(
                  color: Colors.transparent,
                  child: SwitchListTile(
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
                    try {
                      await game.saveSettings();
                      if (!context.mounted) return;
                      game.overlays.remove(GameOverlays.settings);
                    } on PlatformException catch (error, stackTrace) {
                      if (!context.mounted) return;
                      _showSettingsSaveFailure(context, error, stackTrace);
                    } on MissingPluginException catch (error, stackTrace) {
                      if (!context.mounted) return;
                      _showSettingsSaveFailure(context, error, stackTrace);
                    } on SaveWriteException catch (error, stackTrace) {
                      if (!context.mounted) return;
                      _showSettingsSaveFailure(context, error, stackTrace);
                    }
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

  void _showSettingsSaveFailure(
    BuildContext context,
    Object error,
    StackTrace stackTrace,
  ) {
    debugPrint('Could not save settings: $error\n$stackTrace');
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Settings could not be saved. Try again.')),
    );
  }
}
