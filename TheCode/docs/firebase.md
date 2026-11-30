# Firebase Android setup

Run commands from `TheCode/`. This phase initializes Firebase Core, Auth and
Firestore and injects `FirebaseClients` through Riverpod. Account UI, authenticated
navigation and Firestore task persistence are later work: the existing demo still
uses fictional in-memory tasks; production stays signed out.

## Registered environments

| Environment | Firebase project | Android package | Firebase Android app ID |
| --- | --- | --- | --- |
| Development | `tarteeb-402-dev` | `com.tarteeb.tarteeb.dev` | `1:31206833026:android:e7df850fffe18c7ee02d9b` |
| Production | `tarteeb-402-prod` | `com.tarteeb.tarteeb` | `1:238775811764:android:a93dfe0231ce733db5e1e1` |

[Development console](https://console.firebase.google.com/project/tarteeb-402-dev/overview)
and [production console](https://console.firebase.google.com/project/tarteeb-402-prod/overview).
Each project has its own `(default)` Firestore Standard database in `europe-west1`
(Belgium). No billing account is linked by this setup. `firestore.rules` denies
all unrecognized paths; the locally developed [schema rules](schema/firestore-schema.md)
now allow validated owner-scoped documents. The **live deployed rules still deny
all client reads/writes** until the separate rules rollout.
Do not switch to test-mode rules to make an app test pass.

Auth clients are initialized; sign-in providers are not enabled by this task.
Enable the chosen provider in each project's Authentication console when building
the account flow. Google/phone sign-in will also need the relevant debug, upload
and Play App Signing certificate fingerprints; basic Core/Firestore initialization
does not require them. Existing package IDs must not be changed casually.

## Obtain public Android configuration

Authenticate with your own authorized Firebase CLI account (`firebase login`, or
`firebase login --reauth` after a 401). Never use a downloaded service-account key
for the app. Download each registered app's public SDK configuration:

```sh
firebase apps:sdkconfig ANDROID 1:31206833026:android:e7df850fffe18c7ee02d9b --project tarteeb-402-dev --out android/app/src/development/google-services.json
dart run tool/firebase_config.dart development android/app/src/development/google-services.json

firebase apps:sdkconfig ANDROID 1:238775811764:android:a93dfe0231ce733db5e1e1 --project tarteeb-402-prod --out android/app/src/production/google-services.json
dart run tool/firebase_config.dart production android/app/src/production/google-services.json
```

The converter writes `config/development.firebase.local.json` and
`config/production.firebase.local.json`. Both outputs and downloaded SDK files
are ignored. It selects the exact Android package, checks the dedicated project
and rejects service-account files. Runtime validation also checks environment,
package, app ID/sender format and required fields before SDK initialization.

This implementation passes explicit `FirebaseOptions` from Dart. There is no
Google Services Gradle plugin: the downloaded JSON is input to the converter,
not a runtime resource. Bootstrap creates the default app required internally
by Firestore's platform factory and a named app for the exposed clients, both
with the selected environment's options. Auth and Firestore both use
`instanceFor(app: ...)` on the named app; its environment/mode-specific name
isolates live and emulator sessions. No product code uses default clients.
If adding services such as Analytics
or Crashlytics later, revisit their native/default-app setup requirements.

Client API keys and app/project IDs are public identifiers, embedded in the APK;
they are not authorization secrets. Security comes from Auth and Firestore rules.
Never put private keys, service accounts, passwords or access/refresh tokens in
defines, Android resources, assets or source. CI should use workload identity or
its credential store for deployment, independently of the public app settings.

## Debug and release

```sh
# Real development Firebase, debug signing
flutter run -d <android-device-id> --flavor development --dart-define-from-file=config/development.firebase.local.json

# Production Firebase with debug signing, for setup verification
flutter run -d <android-device-id> --flavor production --dart-define-from-file=config/production.firebase.local.json

# Signed production release; configure android/key.properties locally first
flutter build appbundle --release --flavor production --dart-define-from-file=config/production.firebase.local.json
```

Flavor and `APP_ENV` must match. `FIREBASE_MODE` is `disabled`, `emulator` or
`live`. The original `config/development.json` and `config/production.json` keep
Firebase disabled for offline previews and widget tests. Android release startup
requires `live`; missing or mismatched settings display the configuration-error
screen rather than entering the app. This is a runtime guard, not a Gradle build
failure. Emulator mode additionally requires a development debug build. These
Firebase configurations are Android-only; web/iOS continue to support the offline
preview and need separate registrations before live Firebase is enabled there.

Initialization is awaited before `runApp`, with a 20-second timeout and a generic
error screen. It never silently falls back to demo mode after a Firebase failure.
Changing defines requires stopping and rebuilding. Debug/profile/release controls
compilation and signing; development/production controls project identity.

## Firebase Local Emulator Suite

Install the Firebase CLI and a compatible Java runtime (use JDK 21 for the current
Firestore emulator). No Firebase login or real project is needed for these tests.

```sh
firebase emulators:start --only auth,firestore --project demo-tarteeb
```

In another terminal:

```sh
flutter run -d <android-emulator-id> --flavor development --dart-define-from-file=config/emulator.json
```

The CLI binds Auth `9099`, Firestore `8085` and UI `4000` to `127.0.0.1`.
Android Emulator reaches the host through `10.0.2.2`. The synthetic
`demo-tarteeb` project is hardcoded in emulator mode; live options are rejected,
and Firestore disk persistence is disabled. Both clients are redirected before
they are exposed to adapters. If the suite is stopped, operations fail; they do
not fall back to live services. Cleartext HTTP is permitted only by the
`developmentDebug` Android manifest.

For a physical USB device, forward the ports, then override the host explicitly:

```sh
adb -s <device-id> reverse tcp:9099 tcp:9099
adb -s <device-id> reverse tcp:8085 tcp:8085
flutter run -d <device-id> --flavor development --dart-define-from-file=config/emulator.json --dart-define=FIREBASE_EMULATOR_HOST=127.0.0.1
```

Host remapping in FlutterFire is disabled so the USB loopback override is honored.
Only loopback and Android's `10.0.2.2` host are accepted. Remove port forwards
after testing with `adb -s <device-id> reverse --remove tcp:9099` and the same
command for `tcp:8085`.

## Verification

Run checks sequentially to limit local memory use:

```sh
flutter analyze
flutter test
flutter test integration_test/firebase_initialization_test.dart -d <android-device-id> --flavor development --dart-define-from-file=config/development.firebase.local.json
flutter test integration_test/firebase_initialization_test.dart -d <android-device-id> --flavor production --dart-define-from-file=config/production.firebase.local.json
# With the Firebase suite running:
flutter test integration_test/firebase_initialization_test.dart -d <android-emulator-id> --flavor development --dart-define-from-file=config/emulator.json
```

The device test checks the selected project, shared Auth/Firestore app identity,
the Auth state stream and a server-sourced Firestore read returning
`permission-denied` under the deny-all baseline. This is stronger than merely
constructing an SDK client. Emulator mode also signs in anonymously and deletes
that synthetic account. Live tests create no accounts or documents.

See [Firebase verification](firebase-verification.md) for observed results and
remaining physical-device/release checks. Use the same test on a USB device to
record physical-device acceptance. A successful SDK initialization alone does
not prove sign-in, authorization policies or task synchronization.

## Rules deployment

These commands now deploy the local schema/ownership policy and replace the
live deny-all baseline. Use them only as part of the separate reviewed rules
rollout, starting with development.

Always specify the project; no default `.firebaserc` alias is set:

```sh
firebase deploy --only firestore --project tarteeb-402-dev
firebase deploy --only firestore --project tarteeb-402-prod
```

The initial deployed rules deny every read/write, including authenticated users.
The local rules file now contains the schema/ownership policy described in the
[schema guide](schema/firestore-schema.md). Running these deploy commands would
replace the live baseline; review that policy and its verification before rollout.

References: [Flutter setup](https://firebase.google.com/docs/flutter/setup),
[Auth setup](https://firebase.google.com/docs/auth/flutter/start),
[Firestore emulator](https://firebase.google.com/docs/emulator-suite/connect_firestore),
[Auth emulator](https://firebase.google.com/docs/emulator-suite/connect_auth),
and [Firebase configuration objects](https://firebase.google.com/docs/projects/learn-more#config-files-objects).
