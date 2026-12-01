# FR-S04: Onboarding default mode

FR-S05 adds a separate `lastMode`: an explicit later mode switch restores that
mode on relaunch while preserving the initial choice described here. See
[preference restoration](preference-restoration.md).

After creating a private account, the user must explicitly select **Campus** or
**Personal** and press **Save default mode**. Neither option is preselected. The
single-selection UI, view model and repository prevent multiple or empty choices
and duplicate submissions. The matching dashboard opens only after the provider
confirms the write.

The Firebase repository derives `users/{uid}` from the ready authenticated
session. Its transaction updates only `defaultMode`, `defaultModeSelected` and
the server `updatedAt`, preserving the rest of the private profile. Concurrent
initial selections and retries return the first committed choice. A failed or
uncertain write preserves the draft and allows explicit retry. A failed profile
read offers retry and sign out without unlocking a dashboard. Logout/account
changes clear the draft and invalidate pending responses.

`defaultModeSelected` is an additive optional boolean in the profile schema. New
profiles set it to `false`; absent values on older profiles also mean unfinished
mode onboarding. The existing placeholder `defaultMode: campus` is not treated
as a user selection. Completing onboarding atomically writes the chosen mode and
sets the flag to `true`. Rules validate one allowed mode, require owner access,
and prevent completed setup from being reset to incomplete.

Fresh launches and sign-ins without a deep link use the profile's default
dashboard until FR-S05 records a later explicit mode selection. Switching spaces
does not change the initial default; FR-S05 saves a separate latest mode.
Existing users who completed this step can still follow valid protected deep
links. Incomplete accounts must choose first and then open their selected
dashboard. Device-level demo preferences never supply an account's default.
The device remembers only that the introduction was completed so logout and a
later signed-out launch return to sign-in; this does not store the account's mode.
Signed-out sample previews remain exploratory; an account confirms its own
choice after authentication. Firebase-disabled demo behavior is unchanged.

Deploy the updated Firestore rules alongside this app version before using the
feature with a live project. Older strict profile decoders do not recognize the
new field, so coordinate client rollout. No live rules or data are deployed by
this implementation.

## Automated verification

Verified on 2026-12-01: static analysis reported no issues; the full 235-test
unit/widget suite and 44 Firestore security tests passed. After the logout routing
fix, all 50 affected onboarding/routing/authentication tests passed again. All
three Android integration scenarios (default mode, authentication and password
reset) passed together against the Auth/Firestore emulators. Formatting and diff
checks also passed. The suite includes 16 focused default-mode unit/widget tests.

```powershell
flutter analyze
flutter test
```

From `test/firestore_rules/`, run `npm ci` if necessary, then `npm test`. This
tests the profile marker, invalid/combined modes, cross-owner and signed-out
writes, and protection against removing completion, alongside the existing
security suite.

Start an Android emulator, then run from `TheCode/`:

```powershell
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/default_mode_test.dart integration_test/authentication_test.dart integration_test/password_reset_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

Focused unit/widget tests cover empty/single selection, persistence, loading and
save failures, uncertain commits, explicit retries, duplicate taps, late reads
and writes, disposal, strict decoding, large text in light/dark themes and route
guards. The integration scenario creates two fictional accounts through the real
UI, restarts unfinished setup, saves both mode options, reloads the default,
switches accounts and verifies owner isolation and idempotent selection.

## Manual verification scenario

1. Run the development app against the Auth/Firestore emulators. Create a new
   fictional account. Verify the mode step appears with neither option checked.
2. Press **Save default mode** with no choice and check the validation message.
   Select Campus, then Personal. Verify only Personal is checked. Restart before
   saving and verify the account still requires an explicit choice.
3. Select Personal and save. Verify the loading state disables the choices and
   repeated submit, then the Personal dashboard opens. Inspect the own profile:
   `defaultMode` is `personal`, `defaultModeSelected` is `true`, and unrelated
   profile values are preserved.
4. Switch to Campus and restart. Verify Campus restores under FR-S05 while the
   initial profile default remains Personal. Sign out, create a
   second account and select Campus. Verify it opens Campus and cannot read or
   modify the first profile. Sign back into the first account without a deep link
   and verify its latest Campus selection restores without changing its initial default.
5. On an unfinished account, disconnect networking while loading/saving. Verify
   no protected dashboard opens, the appropriate safe error appears, and retry
   works after reconnecting. Sign out during a pending request and confirm that
   a late response cannot reopen the previous user's dashboard.
6. Check both themes, large text and a narrow display. Check that a completed
   account can open a valid dashboard deep link without changing its default.

This manual scenario is supplied for execution; emulator test results are
recorded separately from manual checks.
