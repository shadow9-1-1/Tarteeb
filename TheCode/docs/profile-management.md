# FR-S17 — Profile, theme and notification preferences

Signed-in users open **Preferences** from either workspace. The existing private
profile supports editing the display name and IANA time zone, choosing System,
Light or Dark theme, and enabling/disabling notifications. Save preferences commits
these fields together to `users/{currentUid}`. The display name is trimmed, required
and limited to 80 characters, matching the existing profile schema. Email/password
are authentication credentials and are not edited by this form.

The shared account settings repository and view model own restoration, validation,
busy, failure and confirmed-save states. The reusable `ProfileNameField` shares its
validator with `PreferencesPatch`, so invalid input cannot bypass UI validation.
Firestore transactions preserve owner ID, creation time, onboarding choice and
unrelated fields. Existing rules enforce ownership and the same field bounds;
this feature requires no schema migration or new collection.

Saved theme and notification preferences apply to both modes. Account restoration
reloads the name and preferences from the server. The navigation layer keys the
form by owner, hides it while account state is unavailable, and rejects late writes
from a previous session. Failed saves keep the last confirmed settings and the
editable draft; duplicate saves are blocked. Back/system-back lets users keep
editing or discard an unsaved draft. Saving normalizes the name shown in the form.

Notifications use the existing FR-S13 lifecycle: saving Off cancels this device's
alarms while retaining eligible reminder intentions; saving On reconciles those
intentions. Device permission is separate from the saved preference. Denial does
not prevent profile or preference saves, and delivery feedback remains visible.
Permission is requested when saving a reminder, not when editing the profile.

The offline demo does not represent a registered profile. Use an emulator-backed
or configured Firebase account to exercise profile editing and the Preferences page.

## Verification

Run Flutter analysis, tests and Android builds sequentially:

```sh
flutter test test/features/shared/settings
flutter analyze
flutter test
cd test/firestore_rules
npm test
```

For the Android integration test, start Auth and Firestore emulators from `TheCode/`
using the installed Firebase CLI, then run:

```sh
flutter test integration_test/profile_management_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json
```

The integration scenario refuses live Firebase configurations and creates disposable
emulator accounts. It checks the real form, live theme changes, both modes, server
persistence, app/widget-tree recreation, account switching and cross-owner denial.
It deletes the created Auth users at teardown. Firestore fixtures remain confined
to the disposable emulator. Unit/widget coverage also includes name limits,
normalization, failure/retry, late operations, accessible errors, unsaved changes,
notification cancellation/restoration and denied permission.

Verified on 2026-12-03: all 356 unit/widget tests pass, including 41 settings tests;
all 46 Firestore security tests pass; static analysis and changed-file formatting
checks pass.
The Android development integration also passes on `Medium_Phone_API_37.0` with
local Auth/Firestore emulators (38 seconds of test execution after the build).

## Manual scenario

1. Sign in as A and open Preferences from Campus. Enter a blank name or 81 characters;
   Save must show an inline explanation and leave the saved profile unchanged.
   Confirm a valid 80-character name is accepted. Save a name with outer whitespace
   and verify the displayed saved value is trimmed.
2. Edit the name and press Back or Android system Back. Keep editing must retain
   the draft. Discard changes must return to the workspace without saving it.
3. Save a valid name, time zone and Dark theme. The theme changes after confirmation.
   Return to Personal, reopen Preferences, and confirm the same name and settings.
   Repeat with Light and System; change the OS appearance to check System behavior.
4. Create a future reminder. Save Notifications Off: its pending device alarm must
   be cancelled. Save On: the eligible alarm must return if OS permission is granted.
   Deny OS notification permission and save On again: the preference must still save,
   with delivery feedback explaining why the alarm cannot be delivered.
5. Close and relaunch the app, or sign out and back in. Confirm the saved profile,
   theme and notification preference restore in the selected mode.
6. Sign out of A and sign in as B. B must see only B's profile/preferences. Save a
   different name for B, then return to A and verify A's values are unchanged.
7. Interrupt connectivity during a save. No success should be claimed without
   acknowledgement; the draft remains editable and the error permits retry.
8. Enable a screen reader and 3× text: name errors are announced, all controls remain
   reachable by scrolling, and the discard dialog and saving state are usable.

Actual force-stop/relaunch, OS appearance and screen-reader checks remain manual;
the integration test recreates the app tree and verifies server restoration.
