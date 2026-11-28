# Firebase setup verification

Date: 2026-11-29 (Africa/Cairo). Host: Windows, Flutter 3.47.6 / Dart 3.13.5.

## Cloud setup

- Created dedicated `tarteeb-402-dev` and `tarteeb-402-prod` projects.
- Registered `com.tarteeb.tarteeb.dev` and `com.tarteeb.tarteeb`, respectively.
- Downloaded public Android SDK configs and generated ignored local define files.
- Enabled Firestore and Identity Toolkit APIs. Created `(default)` Firestore
  Standard databases in `europe-west1`; both report `freeTier: true`.
- Compiled and deployed the committed deny-all rules and empty index definitions
  to both projects. No billing upgrade, live test user or test document was created.
- Sign-in provider enablement and account UI are deferred to the authentication task.

## Local checks

- Final `flutter analyze`: no issues. Dart formatting and `git diff --check` passed.
- Unit/widget suite: **96 tests passed**, including environment/project/package
  rejection, release guards, emulator isolation and existing navigation/UI tests.
- Private-key/service-account pattern scan: no matches in repository source or
  Git history. This is a pattern scan, not a guarantee against every secret format.
- Git ignore checks: both public SDK files and both generated local define files
  are ignored. No Admin SDK/service-account credential was downloaded or embedded.
- Development and production debug smoke-test APK scans found no credential
  payload candidates. Each contains one standalone null-terminated private-key
  header string in DEX code, with no key body; this is not a bundled private key.
- The converter rejected development SDK settings for production and preserved
  the existing production define file unchanged.
- Firebase Local Emulator Suite starts successfully on loopback; Auth uses `9099`,
  Firestore uses `8085` (host port `8080` was already occupied), UI uses `4000`.

## Device verification

Android emulator: `Medium_Phone_API_37.0`, device `emulator-5554`.

| Configuration | Result |
| --- | --- |
| Development live (`tarteeb-402-dev`) | Passed |
| Production live (`tarteeb-402-prod`) | Passed |
| Development emulator (`demo-tarteeb`) | Passed |

All three ran `integration_test/firebase_initialization_test.dart` through the
real `main()` entry point, rendered `TarteebApp`, resolved injected clients,
checked project/app identity, observed Auth state and received a server-sourced
Firestore `permission-denied`. The emulator test also signed in anonymously and
deleted the synthetic account. No live accounts/documents were created.

The first device run exposed Firestore's internal default-app lookup when using
named clients. Bootstrap now initializes that required default app with the same
selected options before constructing the isolated named clients; all three
subsequent device runs passed. The production merged Android manifest has the
correct package and no cleartext-traffic override.

First build installed SDK Platforms 34/35 and CMake 3.22.1 using previously
accepted SDK licenses. Later builds completed using the cached toolchain.

## Remaining scope

Physical USB-device testing and a signed release AAB remain separate checks.
No physical device or release signing material was supplied. This task does not
implement account screens, ownership rules or a persistent task repository.
Use [the setup guide](firebase.md) for repeatable live and emulator commands.
