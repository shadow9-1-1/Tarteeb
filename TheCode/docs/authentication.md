# FR-S02: returning-user sign-in and secure logout

Firebase-enabled Android builds now authenticate existing email/password accounts
and provide logout from both protected workspaces. Firebase-disabled builds keep
the existing offline demo or signed-out preview.

## Behavior and boundaries

The shared account repository introduced in FR-S01 now coordinates registration,
sign-in, restoration, profile readiness and logout. `SignInViewModel` owns idle,
submitting, profile-pending, success and failure states. `CredentialFields` shares
the accessible email/password controls, autofill, keyboard submission and password
visibility with registration. Navigation's existing controller owns logout's busy,
failure and retry feedback.

Sign-in trims email whitespace and sends the password unchanged. It rejects
malformed email, empty passwords and passwords over 4096 characters; it does not
apply registration's minimum length to existing credentials. Incorrect passwords
and unknown email addresses receive the same message. Disabled accounts, network
errors, rate limits and unavailable providers receive safe, actionable messages;
raw Firebase errors and credentials are not logged or displayed.

Firebase verifies credentials before the app loads `users/{authenticatedUid}`
through the existing owner-bound store. Existing profile contents and timestamps
are preserved. An unfinished FR-S01 account can finish its missing profile; read
or write failures keep the workspace locked with **Retry profile** and **Sign out**
actions. The profile path never comes from the form. New-device login completes
the local introduction gate and opens the allowed destination or saved mode.

Session restoration reloads the Firebase user, forces token refresh, and confirms
the current owner's profile from the server before granting access. Invalid,
disabled or deleted sessions are signed out; temporary restoration errors remain
at the retryable launch screen. Token/session changes that sign the SDK out revoke
protected access. Administrative changes are checked on restoration; this is not
continuous polling for administrator changes while the app is open.

Logout immediately removes authenticated UI and invalidates cached planning
providers and temporary task repositories. It cancels permission for in-flight
sign-in, registration, profile or restoration work to unlock the app. If a native
Auth request is still finishing, logout waits for it and then clears its SDK
session, so a late credential response cannot undo logout. Repeated logout
requests share the same operation. A native logout failure leaves the UI locked
with **Retry sign out**, without claiming success; sign-in remains blocked until
cleanup succeeds. A failed cleanup must be retried before closing the app because
the SDK may still hold its session. Successful logout clears the native persisted
session and remains signed out after app recreation.

Logout affects this device's Firebase session. It does not delete user records or
revoke all sessions on other devices. Passwords/tokens are never copied into
Firestore or SharedPreferences by application code; Firebase manages native
session persistence. Navigation/theme settings remain device preferences. Profile
persistence is connected; task UI persistence remains the separate FR-S18 work.

The implementation follows Firebase's
[password authentication](https://firebase.google.com/docs/auth/flutter/password-auth),
[session streams and restoration](https://firebase.google.com/docs/auth/flutter/start),
and [Flutter error codes](https://github.com/firebase/flutterfire/blob/main/docs/auth/errors.md).
Live projects still require Email/Password enabled and the existing owner/schema
rules rollout. This change does not deploy rules or alter live Firebase settings.

## Automated checks

Run from `TheCode/`, sequentially:

```sh
flutter analyze
flutter test
```

Focused unit/widget coverage is in `test/features/shared/authentication/`: valid
and invalid credentials, preserved passwords, profile recovery, duplicate submit,
logout races, failed logout retry, invalid restored identities, account isolation,
protected deep links, back navigation, session expiry and large-text layout.
The existing registration tests also exercise the shared account/UI changes.

With an Android emulator and the Firebase CLI dependencies installed:

```sh
test/firestore_rules/node_modules/.bin/firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/authentication_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

On Windows, use the CLI's `.cmd` launcher. The test refuses live Firebase, seeds
two synthetic accounts, uses the real app sign-in/logout controls, verifies private
profile persistence and cross-owner denials, checks protected routes and provider
invalidation, switches accounts, restores an SDK session, and confirms successful
logout survives app recreation. Synthetic Auth accounts are deleted in teardown;
profile fixtures remain only in the disposable emulator because hard deletion is
denied by the existing rules.

## Verification results

Verified on 2026-12-01: analysis reported no issues; all 200 unit/widget tests
passed, including 22 focused FR-S02 tests; both authentication and registration
Android integration tests passed on `Medium_Phone_API_37.0` with local Firebase
Auth/Firestore emulators. The device test checks an empty protected back stack;
the widget suite invokes system Back directly (at the Android root, Back exits
the activity). The local emulators were stopped afterward. No live Firebase
settings, rules or user records were changed.

## Manual verification scenario

These are repeatable manual acceptance steps; the results above are automated.

1. Start local Auth/Firestore emulators for `demo-tarteeb` and launch Android with
   `config/emulator.json`, following [Firebase setup](firebase.md). Use two fictional
   accounts created through **Create account**, then sign out.
2. Open **Sign in**. Submit blank fields and a malformed email; verify field errors
   and no protected content. Submit a wrong password and an unknown email; verify
   the same credentials error. Disconnect networking and retry; verify a connection
   error without false success.
3. Sign in with the first existing account. Confirm the chosen protected workspace
   opens, the existing profile is unchanged, and no second account/profile is
   created. Check password visibility, keyboard submission and repeated taps while
   loading. Repeat from a fresh local installation to check direct returning login.
4. Visit both Campus and Personal, including a task detail/editor route. Tap the
   app-bar **Sign out** button. Confirm both protected branches disappear and a
   fresh sign-in form is shown. Press system Back and revisit protected links;
   neither may reveal cached content.
5. Close and relaunch after successful logout. Confirm the app remains signed out.
   Sign in as the second account and confirm that no first-account temporary tasks
   or profile appear. Run the integration test to verify real SDK cross-owner
   denials; the administrative emulator UI itself bypasses security rules.
6. Sign in, close and relaunch without logging out. Confirm the valid session and
   saved mode restore. In a disposable emulator, disable/delete that test account
   and relaunch; confirm protected content does not open.
7. In disposable emulator rules, temporarily deny profile reads after credentials
   are accepted. Confirm access stays locked with **Retry profile** and **Sign out**.
   Restore the rules and retry; the same account/profile should open. Logout-race
   and native-cleanup-failure scenarios are deterministically covered by unit and
   widget tests with delayed/failing backends.
8. Repeat the form checks in dark mode and at large system text size; verify fields,
   error text and actions remain reachable by scrolling.
