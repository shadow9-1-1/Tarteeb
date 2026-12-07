# FR-S06: Switch active mode with one account

Authenticated users select **Campus** or **Personal** in the shared workspace
navigation. Switching uses the existing account settings view model and
`FirebaseAccountSettingsRepository`; it never signs in, signs out, registers,
copies records or changes the Firebase uid. The repository transaction updates
`users/{uid}.lastMode` and the audit timestamp, preserving the initial
`defaultMode` and unrelated profile fields. FR-S05 restores the confirmed mode
on the next launch. No schema or rules migration is required for FR-S06.

The reusable `ModeNavigationBar` reflects the visible workspace. While saving,
both destinations are disabled and a labeled progress indicator appears; the
current workspace remains visible. A failure keeps the current mode and shows
an error. Select a destination again to retry. An uncertain response requires a
confirmed write even when selecting the previous mode. A confirmed no-op does
not write. Typed `TaskMode` values exclude invalid or combined selections.

Switching requires completed startup/onboarding and an authenticated session.
Requests during another save or sign-out are ignored. Session changes and
disposal invalidate pending navigation; account settings clear at owner
boundaries and ignore late responses. Each mode retains its own navigation
branch, so returning to Campus can restore its task list and scroll position.

Data stays scoped by owner and mode. `OwnerDocumentStore.list` queries
`users/{uid}/{collection}` with `mode == selectedMode` and `archived == false`.
Task providers are keyed by mode, and task details resolve within that mode's
list. Switching changes the profile preference, never a record's mode. Personal
lists therefore cannot display Campus tasks, even via a Campus ID in a Personal
detail URL. Firestore rules continue to enforce owner access.

## Automated verification

Verified on 2026-12-08: static analysis reported no issues; all 177 tests in the
app, account settings, task repository and architecture regression run passed.
The Android Auth/Firestore emulator integration scenario also passed. Android
timed out during the first app startup; relaunching the installed test activity
allowed the same runner to complete successfully. No live project was used.

Run from `TheCode/`:

```powershell
flutter analyze
flutter test test/features/shared/settings/mode_switching_test.dart test/app/mode_switching_test.dart test/features/shared/settings/preferences_screen_test.dart test/app/router_test.dart
```

Focused unit/widget coverage includes stable identity across a round trip, no
extra registration/authentication calls, preservation of unrelated preferences,
mode-filtered lists, duplicate taps, pending and failed saves, uncertain commits,
explicit retry, signed-out/uninitialized/disposed guards and account changes.

Start an Android emulator, then run the Firebase integration scenario:

```powershell
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/mode_switching_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

The integration test rejects live configuration. It creates disposable fictional
accounts, seeds one task per mode, switches through the real UI, checks the uid
after each switch, checks server-confirmed profile persistence and repository
filtering, rejects a wrong-mode detail URL, recreates the app, and verifies a
second account cannot access the first account's records or profile. Test Auth
accounts are removed; profile/task fixtures live only in the disposable emulator.

## Manual verification scenario

1. Start the development app against the Auth/Firestore emulators. Register one
   fictional account, choose Campus and record its uid from the emulator UI.
2. Create a Campus task named `Campus only record`. Select **Personal**, wait
   for saving to finish, and open its task list. Verify the Campus record is
   absent, then create `Personal only record`.
3. Select **Campus** again. Verify its task list still contains the Campus task
   and excludes the Personal task. Confirm the uid is unchanged across all
   three modes and only one Auth account was created. Check that `defaultMode`
   remains `campus` and `lastMode` now equals `campus`.
4. Switch to Personal and restart after saving finishes. Verify Personal opens
   under the same uid and its records remain isolated. Try a Campus task ID at
   `/personal/tasks/<campus-id>`; verify **Task not found**.
5. Disconnect networking before a switch. Verify the old workspace stays visible,
   both mode choices disable while saving, and the error appears after timeout.
   Reconnect and select the desired mode again. Verify the error clears and the
   requested workspace opens. Rapid taps must not submit duplicate writes.
6. Sign out during a pending switch. Verify a late response does not reopen the
   workspace. Sign into a second fictional account and verify it sees only its
   own records and mode preference; then return to the first account.
7. Check the selector with a screen reader, large text, a narrow display, and
   both themes. Confirm the selected and disabled destinations are announced.

This manual scenario is supplied for execution; automated results are recorded
separately.
