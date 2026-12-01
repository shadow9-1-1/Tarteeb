# FR-S03: Provider password reset

Firebase-enabled builds expose **Forgot password?** on the sign-in screen. The
public `/reset-password` route preserves the allowlisted return destination, but
never puts an email address or reset token in the application's URL.

The form validates and trims the email address, then the repository calls
Firebase Authentication's `sendPasswordResetEmail`. Firebase owns email delivery,
action codes, expiry and the hosted password-change page. The app does not look
up accounts, handle reset codes, store passwords, or create a recovery record.
The existing private profile and authenticated session are not changed by a reset
request; no Firestore persistence is needed for this feature.

Successful requests, absent accounts and disabled accounts show the same message:

> If an account can be reset using this email, you will receive instructions.
> Check your inbox and spam folder.

Enable the provider's [email enumeration protection](https://cloud.google.com/identity-platform/docs/admin/email-enumeration-protection)
for production as well. Neutral application messages cannot hide raw provider
responses from clients calling the provider directly. This implementation makes
no changes to live Firebase configuration.

The view model handles idle, submitting, sent, invalid-address, throttled and
failure states. Submission disables editing and navigation and suppresses
duplicate requests. Invalid addresses receive inline errors; throttling asks the
user to wait and offers an explicit retry. Network failures explain that delivery
could not be confirmed. No automatic retries or invented cooldown duration are
used. Raw provider messages are never shown. A disposed form ignores late
responses. Firebase-disabled previews collect no reset email address.

## Automated verification

Verified on 2026-12-01: `flutter analyze` reported no issues; all 219 unit/widget
tests (including the 19 password-reset tests) passed; the Android provider-reset
integration test passed against the Auth and Firestore emulators.

From `TheCode/`:

```powershell
flutter analyze
flutter test
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/password_reset_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

Install the rules-test tooling with `npm ci` in `test/firestore_rules/` if needed,
and start an Android emulator before the integration command. Only the demo
Firebase emulator configuration is allowed by the integration test.

The 19 focused unit/widget tests cover validation, normalization, neutral
confirmations, safe provider error mapping, throttling and explicit retry,
duplicate submission, disposal, public routing, unavailable previews and compact
layouts at large text sizes in light/dark themes.

The Android integration test seeds two fictional accounts, requests a reset from
the actual form, reads the emulator-only email-action endpoint and confirms the
provider code. It checks neutral UI for an unknown address, single-use codes,
old-password rejection, new-password login, unchanged private profile and the
other account's unaffected password. Application code never reads that endpoint.
The emulator suite is disposable; no real reset emails are sent by this test.

## Manual verification scenario

1. Start the Auth/Firestore emulators and run the development app with
   `config/emulator.json`. Register a fictional account, then sign out.
2. Open **Forgot password?**. Submit an empty or malformed address and check the
   inline error. Enter the registered address with surrounding spaces and submit.
   Confirm loading disables editing, navigation and repeated taps.
3. Check the neutral confirmation and that protected screens remain inaccessible.
   Choose **Use another email** and request a reset for an unknown fictional
   address. Confirm the same message appears.
4. Open the reset link printed by the Auth emulator for the registered account
   (the emulator does not deliver email). Complete the provider page. Sign in with
   the new password; verify the old password fails, the link cannot be reused,
   and the same private profile remains. Verify another account still signs in
   with its original password.
5. Disconnect networking and submit another request. Check the safe failure and
   explicit retry behavior. Use the deterministic widget tests to inspect
   throttling and provider-invalid-address states without exhausting real quotas.
6. Check light/dark themes, large text, keyboard submission, **Back to sign in**
   and the preserved return destination. In a Firebase-disabled preview, confirm
   recovery is unavailable and no email field is shown.

This scenario is provided for manual execution. Live email delivery and the
production hosted action page require a separate check with an authorized inbox.
