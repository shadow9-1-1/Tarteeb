# FR-S01: email registration and private profiles

Firebase-enabled Android builds now expose the email/password registration form.
Firebase-disabled builds retain the offline preview. Firebase builds have no demo
workspace access or sample dashboard records.

The SRS requires email/password validation and an owner-only profile, without a
specific password complexity policy. The form and repository both reject malformed
email addresses, blank passwords, passwords shorter than six characters, and
passwords over 4096 characters. Surrounding email whitespace is trimmed; passwords
are passed unchanged. Stricter Firebase password policies produce a meaningful
provider error. Email/password must be enabled in Firebase Authentication; see
[Firebase's Flutter registration guide](https://firebase.google.com/docs/auth/flutter/password-auth).

## Implementation and persistence

`RegistrationViewModel` exposes idle, submitting, profile-pending, success and
failure states. The form uses shared fields/buttons/errors, password visibility,
autofill hints, disabled controls while submitting, keyboard submission and
scrollable large-text layouts. Passwords exist only in the field/request, are
cleared after account creation, and are never stored in Firestore or preferences.

`AccountRegistrationRepository` coordinates Auth and profile persistence through
`FirebaseRegistrationBackend`. The existing `OwnerDocumentStore` writes
`users/{authenticatedUid}` with the schema-v1 `UserDocument`: owner ID, server
timestamps, display name `Tarteeb user`, UTC timezone, Campus initial mode, system
theme and notifications disabled. Email stays in Firebase Auth. No owner/path is
accepted from the registration form. Existing profiles are never overwritten by
registration or recovery.

Auth and Firestore cannot commit atomically. The app therefore grants workspace
access only after profile persistence is confirmed. If Auth succeeds but profile
creation fails, **Retry setup** retries the current account's profile without
creating another Auth account. A server read handles a lost write acknowledgement
idempotently. After relaunch, a current Auth session with no profile stays locked;
open **Create account** to resume setup. Session changes invalidate readiness and
stale operations cannot unlock another account. The existing rules reject other
users' profile reads/writes, root user listings, and unauthenticated requests.

Successful registration continues into the existing mode picker if onboarding is
incomplete, or the selected workspace if already complete. Mode preference remains
the existing device preference (FR-S04); returning-user credential sign-in and
secure logout are now implemented in [FR-S02](authentication.md). Task UI persistence remains separate; its temporary repository is cleared
at account boundaries so a new user cannot inherit another user's session tasks.

Live rules deployment is separate. The documented live deny-all baseline will
prevent profile creation until the existing owner/schema rules are rolled out.
This feature does not deploy rules or alter Firebase project settings.

## Automated verification

Run from `TheCode/`, sequentially:

```sh
flutter analyze
flutter test
npm test --prefix test/firestore_rules
```

The focused tests in `test/features/shared/registration/` cover validation,
normalization, password preservation, duplicate submit, provider errors, profile
retry, uncertain acknowledgements, account changes, restore, transient task
isolation, password visibility, mode navigation and 320-pixel/3x-text layout.

With Auth/Firestore emulators running for `demo-tarteeb`, run:

```sh
flutter test integration_test/registration_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json
```

The integration test refuses live Firebase, creates two synthetic accounts using
the real Android adapter, verifies persisted server timestamps, duplicate-email
handling, idempotent profile creation, session restoration and denied cross-owner
reads/writes/listing. It deletes its Auth accounts afterward; profile documents
remain only in the disposable emulator because hard deletion is denied by rules.

## Manual verification scenario

Automated results on 2026-12-01: `flutter analyze` reported no issues; all 178
unit/widget tests passed (including 16 focused registration tests); all 43
Firestore rules tests passed; the registration integration test passed on
`Medium_Phone_API_37.0` using local Auth/Firestore emulators. The integration test
also confirms that the same valid profile update succeeds for the owner and is
denied for another user. No live Firebase settings or rules were changed.
The manual steps below are a repeatable scenario, not a claimed manual test run.

1. Start Auth/Firestore emulators with `firebase emulators:start --only auth,firestore --project demo-tarteeb`.
   Launch Android using `config/emulator.json` as described in [Firebase setup](firebase.md).
2. Open **Create account**. Submit empty fields, `invalid-email`, and a five-character
   password. Check field errors, no navigation, and no new emulator Auth account.
3. Enter a unique synthetic email and a valid password. Toggle password visibility,
   submit with the keyboard, and tap again while loading. Confirm one account and
   one `users/{uid}` profile in the emulator UI, with matching owner ID, server
   timestamps and no password/email fields. Select a mode and reach its dashboard.
4. Relaunch with the existing Auth session. Confirm the profile restores and is not
   overwritten. Log out from the workspace and register a second synthetic email.
   Confirm a different UID/profile and no first-user session tasks.
5. Run the integration test above to verify that an ordinary authenticated client
   for the second account cannot read/write the first profile or list all profiles.
   The administrative emulator UI bypasses rules, so it is not an access-control test.
6. For partial-failure testing, temporarily deny profile creates in a disposable
   emulator rule copy while allowing owner reads. Register a fresh account. Check
   that the dashboard stays locked and **Retry setup** appears. Restore the normal
   rules and retry; confirm the same Auth UID gains exactly one profile. Repeat
   after closing/relaunching the app and reopening **Create account**.
7. Disconnect networking before submitting another new account. Confirm a safe
   retryable error, no false success, and no raw backend details. Check the form at
   large system text size and in dark mode.
