# Development and production environments

Run all commands from `TheCode/`. These environments use one Flutter entry point
(`lib/main.dart`) and one shared feature implementation.

| Setting | Development | Production |
| --- | --- | --- |
| Android flavor | `development` | `production` |
| Android application ID | `com.tarteeb.tarteeb.dev` | `com.tarteeb.tarteeb` |
| Android launcher label | Tarteeb Dev | Tarteeb |
| Client settings | `config/development.json` | `config/production.firebase.local.json` |
| Task fixtures | Fictional Campus samples | None |
| Backend | In memory by default, explicit emulator or development Firebase | Live Firebase Auth and Firestore |

The app IDs allow both Android variants to coexist. The default Flutter flavor
is `production`. Flavor controls the environment and
debug/profile/release controls compilation and signing. A production **debug**
build is useful for local verification; it is not a store release.

## Configuration rules

`APP_ENV` accepts exactly `development` or `production`. If omitted, the native
`appFlavor` chooses the environment. If both are absent (for example a plain web
run), development is the default. If both are present, they must match. Unknown
values and mismatches show a configuration-error screen before creating a repository;
they never silently switch to development data.

For production Android, follow [Firebase setup](firebase.md) to generate
`config/production.firebase.local.json`. The native production build includes
only allowlisted public settings from this file. An explicit Firebase define
set takes precedence and must be complete. Production Android with missing,
disabled or mismatched Firebase settings displays a configuration error.

For development, the committed files are non-secret examples. Optional local overrides:

```sh
cp config/development.json config/development.local.json
flutter run --flavor development --dart-define-from-file=config/development.local.json
```

In PowerShell, use `Copy-Item` in place of `cp` if preferred. `*.local.json` under
`config/` is ignored. Changing defines requires a stop/rebuild; hot reload does not
replace compile-time settings. Web and iOS remain outside the live Android scope.

## Commands

```sh
# Android development: install or produce a debug APK
flutter run -d <android-device-id> --flavor development --dart-define-from-file=config/development.json
flutter build apk --debug --flavor development --dart-define-from-file=config/development.json

# Android production, debug-signed for local inspection
flutter run -d <android-device-id>
flutter build apk --debug

# Web production preview (no native flavor)
flutter run -d chrome --dart-define-from-file=config/production.json
flutter build web --dart-define-from-file=config/production.json

# macOS/Xcode only: same public production settings, existing Runner scheme
flutter run -d <ios-device-id> --dart-define-from-file=config/production.json
```

Debug APKs appear under `build/app/outputs/flutter-apk/`, named
`app-development-debug.apk` and `app-production-debug.apk`.

## Release signing

Development and production debug builds need no private signing setup. For a
signed release, copy `android/key.properties.example` to `android/key.properties`,
fill in local passwords/alias and a keystore path, and keep the keystore outside
the repository. `storeFile` accepts an absolute path (forward slashes work on
Windows) or a path relative to `android/`.

```sh
flutter build appbundle --release --flavor production --dart-define-from-file=config/production.firebase.local.json
```

Release builds use the private signing configuration only when it exists. They
never fall back to the debug key. Without a signing file, Gradle has no release
signing configuration: an APK may be unsigned and a signed publishing workflow
cannot complete. A present but incomplete signing file fails with the missing
property name, not its secret value. Release signing and Play Store publication
require a team signing key. Android production uses password authentication,
private Firestore repositories and profile-backed mode selection.

## Reproducibility and credentials

- Flutter 3.47.6 / bundled Dart 3.13.5 are pinned via `.fvmrc`; the README also
  supports installing that SDK directly. Do not run `flutter upgrade` or
  `flutter pub upgrade` as onboarding steps.
- Commit `pubspec.lock`; it pins the complete application dependency graph.
  Gradle 9.3.1, Android Gradle Plugin 9.1.0 and Kotlin 2.4.0 are pinned in the
  existing Android scaffold. Android SDK levels/NDK come from the pinned Flutter SDK.
- JSON defines are embedded in app binaries and are **not secret storage**.
  Never add service-account keys, passwords, access tokens, signing secrets or
  private student data to defines, assets, fixtures, screenshots, or source.
- Git ignores local environment/configuration files, Firebase configuration,
  signing keys, FVM caches, build outputs and SDK-local paths. Ignore rules do not
  remove secrets that were already tracked. Review `git diff --cached` before committing.
- Firebase clients now use dedicated projects and matching native registrations.
  See [Firebase setup](firebase.md) for generating `*.firebase.local.json` files.
  Android release builds require live Firebase. Authentication and Firestore
  security rules enforce access to each account.

## Troubleshooting

| Symptom | Action |
| --- | --- |
| Android command-line tools missing | Install Android SDK Command-line Tools through Android Studio's SDK Manager, then rerun `flutter doctor -v`. |
| Licenses unknown/not accepted | Review and accept them yourself using `flutter doctor --android-licenses`. |
| No Android device | Start an emulator or connect a USB-debugging device; confirm it in `flutter devices`. |
| SDK/NDK missing | Install API 36, build-tools 36.0.0 and NDK 28.2.13676358 in SDK Manager. |
| Java/Gradle compatibility error | Check the Java path in `flutter doctor -v`; use a supported JDK and, if needed, `flutter config --jdk-dir=<local-jdk-path>`. |
| No matching Android variant | Supply `--flavor development` or `--flavor production`. |
| Configuration-error screen | Match `--flavor` and the JSON's `APP_ENV`, then stop and rebuild. |
| Old paths after moving the checkout | Run `flutter clean` and `flutter pub get` inside `TheCode`. |
| Gradle cannot read transform `workspace/metadata.bin` | Close builds using that Gradle cache, then retry with a fresh `GRADLE_USER_HOME` or repair the specific failed cache entry. Do not delete shared caches while other builds use them. |

References: [Flutter Android flavors](https://docs.flutter.dev/deployment/flavors)
and [Android release signing](https://docs.flutter.dev/deployment/android).
