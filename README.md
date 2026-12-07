# Arcane Sword & Sorcery

A pixel-art arena survival game built with Flutter and Flame. Survive ten
increasingly difficult rounds, find four ancient shrines, collect XP, and
choose upgrades to build a stronger hero.

## Play

- Move with **WASD** or the **arrow keys**. Touch devices can use the on-screen
  joystick, which can also be enabled in Settings.
- The sword attacks automatically when enemies are in range.
- Explore the arena to discover basic magic, a stronger sword, a barrier, and
  an inferno burst.
- Collect enemy XP drops to level up and select one of up to three upgrades.
- Press **Esc** or **P** to pause. Runs pause automatically when the app loses
  focus.
- A run ends when health reaches zero or after completing round ten. Best
  score, kills, and survival time are saved locally on the device.

## Development

Requirements: Flutter stable, Dart SDK `^3.14.2`, and platform build tools for
the target you are building.

```sh
flutter pub get
flutter analyze
flutter test
flutter run
```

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
