# Local settings and persistence

## FR-S21 · Signed-in startup

After authentication and profile verification, the account settings view model
starts a local read alongside the existing default-mode check. Once onboarding
is complete, a valid snapshot opens the saved workspace and supplies its theme,
focus durations, switches and time zone while the profile refresh runs. A thin
progress bar indicates the refresh. Sign-in, profile checks and onboarding
still require their usual confirmation. This feature does not provide offline
login or queue offline edits.

Each successful profile read or transaction replaces one JSON string in
SharedPreferences, keyed by `tarteeb.{firebaseAppName}.account-settings.v1.{encodedUid}`.
The named Firebase app distinguishes environment and emulator/live builds.
The UID uses URL-safe Base64 for key encoding. SharedPreferences is unencrypted.
The value contains only `lastMode`, `theme`, `timeZone`, `notificationsEnabled`
and the seven `focusSettings` fields below. Display names, credentials, session
state, onboarding decisions and user records stay out of the snapshot. Sign-out
clears the active state and invalidates pending responses. The local copy remains
available to that account on this installation.

- A missing, malformed, incomplete or unreadable snapshot falls back to the
  existing profile load with retry and sign-out. The next successful read
  repairs the local copy. Local reads have a 500 ms budget.
- A newer server mode updates the initial dashboard only if the user entered
  through the saved mode and has stayed there. Explicit links take precedence.
- When the refresh fails, the workspace keeps its cached settings and offers
  **Retry**. Mode changes, preference edits and notification scheduling wait
  for confirmation. This prevents a stale form from overwriting a newer profile.
- Failed or uncertain transactions never cache a draft. A failed local write
  or a wait longer than one second shows a warning without reversing a confirmed
  profile save. The next successful load or save attempts local persistence again.

### Manual verification

1. In the Android development build using the Auth and Firestore emulators,
   register account A, choose Campus and switch to Personal. Save Dark theme,
   `Africa/Cairo`, notifications on, 45 session minutes and sound off.
2. Force-stop the app after confirmation. Keep its data and relaunch. To observe
   the cache separately in a disposable debug build, temporarily add
   `await Future<void>.delayed(const Duration(seconds: 10));` at the start of
   `FirebaseAccountSettingsRepository.read`. Verify that Personal, Dark and
   the 45-minute timer are available during refresh. Check all fields after
   confirmation and remove the delay.
3. Change the profile on a second device to Campus and Light. Relaunch the first
   device and verify it converges to the updated settings. Repeat with a direct
   Personal link and verify that the link stays open.
4. Sign out, register B and choose Campus. Check the system theme, UTC and
   25-minute focus defaults. Return to A and check A's own settings.
5. Interrupt only the settings read after authentication and onboarding.
   Verify that cached values remain available, edits are disabled and **Retry**
   restores editing after reconnection. Interrupt a save and check that no
   unconfirmed value replaces the last locally saved settings.

### Automated verification

On 2026-12-21, Flutter analysis reported no issues and all 81 focused tests
passed. Both Android phases passed on `Medium_Phone_API_37.0` with disposable
Auth and Firestore emulators. After a force-stop, the second process verified
the local snapshot before the app could refresh it, then checked that a second
account had independent settings. These checks did not measure startup latency.

Run from `TheCode/` with an Android emulator available.

```powershell
flutter analyze --no-pub
flutter test --no-pub test/features/shared/settings test/app/account_settings_startup_test.dart test/app/settings_persistence_test.dart test/app/mode_switching_test.dart test/app/router_test.dart test/app/focus_navigation_test.dart test/features/shared/focus/focus_widget_test.dart test/architecture
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-tarteeb "powershell -NoProfile -File tool/verify_settings_relaunch.ps1"
```

## Device preferences for demo and public navigation

`features/shared/settings/domain/SettingsRepository` exposes typed reads and
setters for theme, selected mode and focus preferences. The domain has no Flutter
or storage SDK dependency. `PreferencesSettingsRepository` implements it using
the existing pinned `shared_preferences` dependency and its cache-free
`SharedPreferencesAsync` API (Android uses its default DataStore backend).

### Stored values and defaults

Keys are namespaced by build environment. Development and production cannot read
each other's settings. The adapter owns exactly these three versioned keys:

| Key suffix after `tarteeb.{environment}.settings.v1.` | Encoding | Default |
| --- | --- | --- |
| `theme` | Stable string: `system`, `light`, `dark` | `system` |
| `mode` | Stable string: `campus`, `personal` | `campus` |
| `focus` | JSON object containing only the fields below | Defaults below |

| Focus field | Valid values | Default |
| --- | --- | --- |
| `sessionMinutes` | Integer 1–180 | 25 |
| `shortBreakMinutes` | Integer 1–60 | 5 |
| `longBreakMinutes` | Integer 1–60 | 15 |
| `sessionsBeforeLongBreak` | Integer 1–12 | 4 |
| `autoStartBreaks` | Boolean | false |
| `autoStartSessions` | Boolean | false |
| `soundEnabled` | Boolean | true |

Enums are encoded explicitly, never as ordinal indexes. Missing keys, unknown
enum strings, malformed JSON, unexpected platform types and invalid focus fields
use defaults. Fields recover independently so one corrupt value does not discard
other valid settings. Unknown JSON fields are ignored and never copied to writes.
Invalid focus values supplied through the typed constructor throw `RangeError`
in release as well as debug builds.

Reads do not rewrite storage. Actual platform/I/O errors propagate for retry;
they are not treated as corrupt data. Writes are awaited and serialized within
the app's shared repository; a failed write reaches its caller without blocking
later saves. Separate theme/mode keys prevent one setting update from replacing
another. Focus fields are saved together in one JSON value. This is a single-app
settings writer, not a transactional multi-process database.

### App integration and upgrade behavior

`createApp` supplies one repository through `settingsRepositoryProvider` and
shares it with `PreferencesNavigationStore`. It restores theme into
`MaterialApp`, using the system theme while loading or if the theme read fails.
`SettingsActions.setTheme` refreshes the active app after a successful save;
`setFocus` refreshes `focusSettingsProvider`. Both return failures to their caller.
Signed-in consumers use the account preferences above through the same actions
and providers.

```dart
await ref.read(settingsActionsProvider).setTheme(ThemePreference.dark);
await ref.read(settingsActionsProvider).setFocus(
  FocusSettings(sessionMinutes: 45, soundEnabled: false),
);
final focus = ref.watch(focusSettingsProvider);
```

Navigation remains the active mode authority. Onboarding completion and the last
allowlisted child route stay in `tarteeb.{environment}.navigation.v1`; navigation
writes also persist the typed selected mode. Route queries/fragments are removed
before saving. Existing installs without a new mode key infer their mode from
the old local route. Once a mode key exists it takes precedence; a conflicting
old route restores the chosen mode's root. Corrupt navigation restores onboarding
and the selected mode's root. Explicit deep links still take precedence.

The two navigation/settings writes are not atomic. If mode saves but the route
write fails, the next launch can restore the mode root rather than the child
route. The navigation controller reports a save failure and remains usable.

### Device preference privacy

These preferences are device-local UI choices, shared by sessions on that
installation. They contain no passwords, access/refresh tokens, Firebase
credentials, authentication claims or user records. The repository offers no
arbitrary key/value setter. Authentication remains owned by the authentication
adapter/Firebase SDK; a saved mode or onboarding flag cannot sign a user in.
Theme and focus preferences may remain after sign-out.

Preferences are not encrypted storage and are not suitable for critical records
or timer history. Even an awaited preference write is not a guarantee against
sudden power loss; see the [plugin's persistence contract](https://pub.dev/packages/shared_preferences).

### Device preference verification

Verified on 2026-11-30 (Africa/Cairo), Flutter 3.47.6 / Dart 3.13.5:

- `flutter analyze`: no issues.
- `flutter test`: all **143 unit/widget tests passed** (18 new settings tests).
- Native Android restart: both write and read phases passed on
  `Medium_Phone_API_37.0`, with an explicit force-stop between processes and
  `--no-uninstall` in both commands. The read phase cleared its test keys.
- Dart formatting and `git diff --check` passed.

Run from `TheCode/`:

```sh
flutter analyze
flutter test
```

Repository tests cover enum/focus round trips, absent/corrupt values, field-level
recovery, legacy mode restoration, namespace isolation, exact write fields,
rapid saves and platform failure recovery. Provider tests cover refresh after
successful saves. App tests recreate the entire app and provider scope, restore
mode/theme/focus, check live theme changes and confirm that sign-in is still
required. Existing routing tests retain deep-link and session-expiry coverage.

For a real Android process restart, run these in order with a test device. The
test uses only `settings-restart-test` keys. It does not initialize Firebase.
Substitute your device ID and SDK's `adb` path as needed:

```sh
flutter test integration_test/settings_persistence_test.dart -d emulator-5554 --flavor development --no-uninstall --dart-define=SETTINGS_TEST_PHASE=write
adb -s emulator-5554 shell am force-stop com.tarteeb.tarteeb.dev
flutter test integration_test/settings_persistence_test.dart -d emulator-5554 --flavor development --no-uninstall --dart-define=SETTINGS_TEST_PHASE=read
```

The second process asserts the saved Personal mode, dark theme, 45-minute focus
duration and disabled sound, then removes only the isolated test keys. Do not
uninstall or clear app data between phases; those intentionally remove preferences.
The pinned Flutter version uninstalls integration-test apps by default, so both
commands require `--no-uninstall` to exercise process restart correctly.
