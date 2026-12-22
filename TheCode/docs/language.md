# FR-S24 · English and Arabic

## Decision record before implementation

FR-S24 covers the interface in both workspaces. NFR-12 calls for centralized
messages and locale-aware dates and times. Use English and Arabic, follow
the device language on first use and fall back to English for other languages.
Keep a manual choice across navigation and restart on this installation.

| Review | Decision |
| --- | --- |
| Providers and licenses | Use the pinned Flutter SDK's flutter_localizations, Material, Widgets and Cupertino delegates, and the existing shared_preferences plugin. These use BSD-3-Clause licenses. Retain license notices with the app. Ship the Arabic catalog with the application. |
| Permissions | No additional OS permission, remote translation API, Firestore access or service credentials. |
| Privacy | Save only a validated language code under an environment-specific local key. Separate public/demo preferences from each signed-in account. Never submit content for translation. Preserve user text, credentials, URLs, stable identifiers, stored dates and portable JSON. |
| Feasible acceptance | Switch from public screens and either workspace without resetting the router or losing a draft. Arabic reads right to left with localized Material controls and calendar formatting. English restores left-to-right layout. A failed save must not claim persistence. Missing or invalid preferences fall back safely. Check account changes and restart. |

Language is a device preference. It does not change account data on other
devices. Sample records, provider data and text entered by users keep their
original language.

## How the choice works

The globe menu offers **System language**, **English** and **العربية**.
The shared public/demo choice is the initial default for accounts on this
installation. A signed-in selection, including an explicit System choice,
overrides that default only for the current account. Signing out restores the
public choice. Account deletion clears the local override. No profile migration
or Firestore rule change is required.

The menu disables input during reads and writes. On a read failure the app
uses the device locale. On a write failure the previous language stays in
effect. Reopen the menu to see the error and select a language again.

UI messages live in `lib/core/l10n/arabic_messages.dart`. Use `context.tr`
with numbered arguments for variable values and keep domain values stable.
Flutter's localization delegates supply text direction, date pickers,
calendar labels and system control translations. Editable dates retain their
input format. The operating system controls its own permission and file dialogs.

Use `context.displayTime` after resolving an instant to the intended zone.
Calendar, activity, exam and task-order times use the locale and Android's
24-hour preference. Date-only labels keep their calendar day. The English
detail views retain ISO dates and Arabic uses Material short dates. Elapsed
countdowns keep minutes and seconds in that order in both directions, with
a localized spoken label. See [accessibility checks](accessibility.md).

## Manual verification

1. Start a fresh development installation with an Arabic device locale.
   Check that the welcome screen reads right to left. Choose English from
   the globe and confirm that the title, back arrow and onboarding steps
   change direction. Dismiss the menu without choosing and verify no change.
2. Sign in as test account A. Choose العربية in Campus, open the calendar
   and check Arabic weekday and month names. Switch to شخصي and open
   المهام الشخصية. Submit an empty task and check the Arabic validation.
3. Type `Campus • ملاحظاتي` as a title, switch to English while editing
   and confirm the draft remains intact. Save, then switch to Arabic.
   Verify the confirmation changes language and the task title stays intact.
4. Open Preferences and check the profile fields and export action. Close
   and reopen the app. Confirm Arabic remains active. Sign out, sign in
   as account B and confirm English. Return to A and check Arabic again.
5. Choose لغة الجهاز and change the device language between English and
   Arabic. Check navigation order, dates and back arrows. Repeat on a narrow
   display with enlarged text and verify that actions remain reachable.

## Automated checks

Run from `TheCode` with a disposable Android emulator and the Firebase
CLI installed under `test/firestore_rules`.

```powershell
flutter analyze --no-pub
flutter test --no-pub test/features/shared/settings/language_test.dart test/app/language_test.dart
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-tarteeb "flutter test --no-pub integration_test/language_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

## Verification on 2026-12-22

Flutter analysis passed. The existing 913 tests and nine focused language
tests passed in separate runs. The Android integration test passed on
`Medium_Phone_API_37.0` with disposable Auth and Firestore emulators. It
checked RTL, both modes, Preferences, the saved choice after remounting
the app and isolation between two accounts. The manual scenario covers
a full process restart and changing the device language.
