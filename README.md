# Arcane Sword & Sorcery

A pixel-art arena survival game built with Flutter and Flame. Survive 15
increasingly difficult rounds, defeat bosses, find ancient shrines, collect XP,
and choose upgrades to build a stronger hero.

## Play

- Move with **WASD** or the **arrow keys**. Touch devices can use the on-screen
  joystick, which can also be enabled in Settings.
- The sword attacks automatically when enemies are in range.
- Ranged casters keep a data-defined 448–512 game-pixel standoff and fire
  within 640 pixels.
- Explore the arena to discover basic magic, a stronger sword, a barrier, and
  an inferno burst.
- Collect enemy XP drops to level up and select one of up to three upgrades.
- Standard rounds last about 75 seconds, with a 3–5 second breather between
  rounds. Bosses appear on rounds 5, 10, and 15; defeating the round-15 boss
  unlocks endless mode, where bosses return every five rounds.
- Boss rounds continue until the boss is defeated. After 120 seconds the boss
  enrages and deals 50% more damage; normal enemy spawning is reduced by half
  while the boss is active.
- Press **Esc** or **P** to pause. Runs pause automatically when the app loses
  focus.
- Press **F3** to toggle the live FPS and entity-count diagnostics; the HUD
  moves down while diagnostics are visible and returns when they are hidden.
- A run ends when health reaches zero; standard-mode victory requires defeating
  the round-15 boss. Best score, kills, survival time, and the endless-mode
  unlock are saved locally on the device. Existing V1 scores and settings
  migrate automatically into the versioned V2 save.

## Development

Requirements: Flutter stable, Dart SDK `^3.14.2`, and platform build tools for
the target you are building.

Current content data and typed schemas live in
[`lib/game/data/definitions.dart`](lib/game/data/definitions.dart). The V1
catalogs are populated; relic, class, arena, and achievement catalogs remain
empty until their feature phases. Definition validation and the documented
4× sprite-size tiers are covered by the test suite. Each boss has a unique
two-frame sprite sheet rendered at its large, huge, or giant data-defined tier.

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

For local content testing, opt into the QA panel with
`--dart-define=ENABLE_QA_TOOLS=true`. For example:

```sh
flutter run -d windows --dart-define=ENABLE_QA_TOOLS=true
flutter build windows --release --dart-define=ENABLE_QA_TOOLS=true
flutter build apk --release --dart-define=ENABLE_QA_TOOLS=true
```

The QA panel is absent by default. Opening it marks the current run as a
practice run, so its score and progression are not saved. The same
`--dart-define` can be used with other Flutter targets.

Supported and configured build targets are Android, Windows, Linux, and web.
The GitHub Actions workflows analyze and test the project, build the desktop,
Android, and web targets, deploy web builds to GitHub Pages, and publish
tagged desktop and Android releases.

```sh
flutter build apk --release
flutter build appbundle --release
flutter build windows --release
flutter build linux --release
flutter build web --release
```

## Android release signing

Local release builds without signing variables use the debug key. The tagged
release workflow requires a private upload keystore and fails if signing
secrets are missing; it never publishes a debug-signed APK as a tagged release.

Create and back up an upload keystore outside the repository. Add these GitHub
Actions repository secrets:

- `ANDROID_KEYSTORE_BASE64` — base64-encoded keystore file.
- `ANDROID_KEYSTORE_PASSWORD` — keystore password.
- `ANDROID_KEY_ALIAS` — upload key alias.
- `ANDROID_KEY_PASSWORD` — upload key password.

Keep the keystore and passwords private and backed up. Do not commit them to
the repository. The release workflow decodes the keystore into the ephemeral
runner's temporary directory and passes its path to Gradle.

On Windows, `keytool` is available with a JDK. This creates a key and prompts
for passwords; run it from a secure directory, not the repository:

```powershell
New-Item -ItemType Directory -Force C:\secure | Out-Null
keytool -genkeypair -v -keystore C:\secure\arcane-upload.jks `
  -alias arcane-upload -keyalg RSA -keysize 2048 -validity 10000
$keyBase64 = [Convert]::ToBase64String(
  [IO.File]::ReadAllBytes('C:\secure\arcane-upload.jks')
)
Set-Clipboard -Value $keyBase64
```

Paste the clipboard value into the `ANDROID_KEYSTORE_BASE64` GitHub secret, and
store the remaining three values as their matching secrets. Keep a separate
secure backup of the keystore; losing it can prevent future updates signed
with the same upload key.
