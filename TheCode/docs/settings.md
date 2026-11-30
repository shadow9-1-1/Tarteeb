# Local settings and persistence

`features/shared/settings/domain/SettingsRepository` exposes typed reads and
setters for theme, selected mode and focus preferences. The domain has no Flutter
or storage SDK dependency. `PreferencesSettingsRepository` implements it using
the existing pinned `shared_preferences` dependency and its cache-free
`SharedPreferencesAsync` API (Android uses its default DataStore backend).

## Stored values and defaults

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

## App integration and upgrade behavior

`createApp` supplies one repository through `settingsRepositoryProvider` and
shares it with `PreferencesNavigationStore`. It restores theme into
`MaterialApp`, using the system theme while loading or if the theme read fails.
`SettingsActions.setTheme` refreshes the active app after a successful save;
`setFocus` refreshes `focusSettingsProvider`. Both return failures to their caller.
Focus controls and a running timer UI are outside this adapter task; the typed
settings and provider are ready for those consumers.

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

## Privacy boundary

These preferences are device-local UI choices, shared by sessions on that
installation. They contain no passwords, access/refresh tokens, Firebase
credentials, authentication claims or user records. The repository offers no
arbitrary key/value setter. Authentication remains owned by the authentication
adapter/Firebase SDK; a saved mode or onboarding flag cannot sign a user in.
Theme and focus preferences may remain after sign-out.

Preferences are not encrypted storage and are not suitable for critical records
or timer history. Even an awaited preference write is not a guarantee against
sudden power loss; see the [plugin's persistence contract](https://pub.dev/packages/shared_preferences).

## Verification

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
