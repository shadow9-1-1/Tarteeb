# Tarteeb

Smart Planning & Productivity Platform for Campus and Personal planning.

The complete Flutter project is in **[TheCode](TheCode/)**, including Android,
iOS, web, shared Dart source, tests, configuration, and architecture documentation.
Original project requirements remain in [Documents](Documents/).

```text
TheCode/
  android/       Android app
  ios/           iOS app and Xcode workspace
  web/           Web app
  lib/           Shared Flutter source for all platforms
  test/          Automated tests
  tool/          Screenshot tooling
  docs/          Architecture, ADR, verification, and screenshots
  pubspec.yaml   Dependencies and SDK constraints
  pubspec.lock   Locked dependency versions
```

Run commands from `TheCode`:

```sh
cd TheCode
flutter pub get
flutter run -d <android-device-id>
```

Android defaults to the live production app. On a fresh checkout, first
generate the ignored `config/production.firebase.local.json` using the
[Firebase setup](TheCode/docs/firebase.md). Choose a device from
`flutter devices`. The offline fixtures require `--flavor development`.
Development and production use different Android app IDs. See the
[environment and signing guide](TheCode/docs/environments.md) for production.
Phase 2 Firebase projects, Auth/Firestore initialization and emulator commands
are documented in [Firebase setup](TheCode/docs/firebase.md).
iOS builds require macOS and Xcode; use `flutter run -d <ios-device-id>` without
an Android flavor flag.

See the [project README](TheCode/README.md) for setup and checks, and the
[architecture](TheCode/docs/architecture.md) for the layered structure.
