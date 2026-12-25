# Lumadrive Control

Lumadrive Control is the control app for Lumadrive.

## Developer demo

Run the ordinary app screens against virtual hardware, without Bluetooth or an
internet connection:

```sh
flutter run -t lib/main_demo.dart -d <device-id>
```

In VS Code, select **Lumadrive Demo (virtual hardware)** in Run and Debug.

The demo automatically connects to one controller with two nodes, three strips
and six independently placeable RGB LEDs. Modes, rules, animations, layout,
identification, diagnostics and firmware updates use shared simulated device
state. The firmware release and download are local fixtures; OTA never flashes
hardware. Identification and light previews are recorded in the DEMO bar;
the existing animation preview renders locally on the phone.

Open the controls beside the DEMO bar to slow operations, take a node offline,
drop/reconnect the link, change the configuration externally, fail the next
device operation or OTA, start with an empty configuration, or reset the demo.
An operation failure is consumed by the next request, including background reads.
Reset replaces the entire demo session, including editors and navigation.

The database and drafts live in memory, isolated from normal app data. Changes
survive navigation and reconnects within a session; resetting or restarting the
process restores the fixtures. The production entry point (`lib/main.dart`)
does not import the demo or expose a user-facing switch. Use a native Flutter
target supported by this project; this entry point does not add web support.

The emulator exercises application flows and transport clients, not ESP32
rendering, actual Bluetooth permissions/pairing, radio timing or physical LEDs.

```sh
flutter test test/demo_test.dart
```

## Formatting hook

Run `git config --local core.hooksPath .githooks` once after cloning to enable
the pre-commit formatter. It formats staged Dart files with `dart format` and
skips generated bindings. Dart must be on `PATH`, available through the Flutter
SDK in `android/local.properties`, or specified with `DART_BIN` or
`FLUTTER_ROOT`. Partially staged files are formatted in the Git index only;
unstaged edits remain untouched.

## Versioned builds

Build with the wrapper to derive the app version from the nearest reachable Git
tag named `vMAJOR.MINOR.PATCH` (or `MAJOR.MINOR.PATCH`):

```sh
bash tool/flutter_versioned.sh build apk
bash tool/flutter_versioned.sh --print-version
```

For example, tag `v0.1.1` produces build name `0.1.1`. Commits after the tag
keep that build name; the wrapper prints the full Git description, including
the commit and `-dirty` suffix, for identification. Without a reachable version
tag, the build name is `0.0.0`.

The numeric build number defaults to the number of commits reachable from
`HEAD`. It is stable for a commit, but may not increase across branches or
rebases. For published builds, use a monotonically increasing CI build number,
for example `LUMADRIVE_BUILD_NUMBER=42 bash tool/flutter_versioned.sh build apk`.
Shallow checkouts must be unshallowed or provide this override, and need the
release tags fetched to derive the intended version.

Android debug and release builds, including IDE launches and direct
`flutter build apk` calls, use the Git description as the version name
(including the commit and `-dirty` when applicable) and the reachable commit
count as the build number. Explicit Flutter build name and number overrides
take precedence when they differ from the `pubspec.yaml` defaults. If Git is
unavailable, Android falls back to `pubspec.yaml`. Other platforms use the
wrapper for Git-derived versioning.

## Getting Started

This project is a starting point for a Flutter application.

A few resources to get you started if this is your first Flutter project:

- [Learn Flutter](https://docs.flutter.dev/get-started/learn-flutter)
- [Write your first Flutter app](https://docs.flutter.dev/get-started/codelab)
- [Flutter learning resources](https://docs.flutter.dev/reference/learning-resources)

For help getting started with Flutter development, view the
[online documentation](https://docs.flutter.dev/), which offers tutorials,
samples, guidance on mobile development, and a full API reference.
