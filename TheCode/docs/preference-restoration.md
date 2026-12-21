# FR-S05: Restore mode and preferences

Firebase-enabled accounts restore their latest explicitly selected mode, theme,
time zone, notification preference and focus preferences from `users/{uid}`.
The **Preferences** button in the workspace opens the reusable form. Saves show
pending, confirmed and retryable failure states; invalid time zones and focus
ranges are rejected before persistence. Switching Campus/Personal waits for a
confirmed save before changing dashboards. Selecting the already saved mode does
not write again. Valid deep links are honored without rewriting the saved mode.

The initial FR-S04 `defaultMode` remains unchanged. `lastMode` takes precedence
after a user explicitly switches mode. Before that, restoration uses the initial
default. Public previews and the Firebase-disabled demo retain their existing
device preferences. Account preferences never come from another user's state or
from shared device settings.

The account repository derives the owner from the ready Auth session and uses
server reads and transactions. Updates patch only requested preference fields,
preserving unrelated profile values and concurrent edits. It checks the owner
before and after asynchronous operations. The view model clears state at every
account boundary and ignores late responses. No passwords, tokens or account
preferences are copied into device navigation preferences.

Restoration follows authenticated profile/mode onboarding. With a validated
[FR-S21 local snapshot](settings.md), the workspace can open during the settings
refresh. Without one, protected screens wait for profile settings. A failed
refresh offers retry and sign-out. A save failure preserves the
draft and last confirmed settings. There are no automatic mutation retries at
the application layer; Firestore transactions may retry contention. Repeating
the same patch after an uncertain response is idempotent.

## Missing-value behavior

| Missing field | Restored value |
| --- | --- |
| `lastMode` | Initial `defaultMode` |
| `defaultMode` | Campus; the existing completion marker still determines whether onboarding is required |
| `theme` | System |
| `timeZone` | UTC |
| `notificationsEnabled` | False; never grants OS permission |
| `focusSettings` or individual focus entries | 25/5/15 minutes, four sessions, automatic starts off, sound on |

Only missing preference values receive defaults. Present invalid values and
unknown schema fields remain rejected. Ownership, schema version, audit metadata
and profile identity are never fabricated. Missing legacy preference fields are
filled on a subsequent explicit write; reading does not modify the profile.

`lastMode` and `focusSettings` are optional profile fields. Firestore rules enforce
owner access, a single valid mode, supported themes, known time zones and bounded
focus values. Deploy the changed rules with this client version before live use.
Older strict clients do not understand these additional fields, so coordinate
rollout. This work does not deploy live rules or modify live accounts.

## Automated verification

Verified on 2026-12-01: static analysis reported no issues; all 252 unit/widget
tests and all 45 Firestore security tests passed. After the final uncertain-save
handling and legacy-field repair adjustments, 34 affected preference/onboarding
and architecture tests passed again. Both Android process-relaunch phases passed
with installation data retained across an explicit force-stop. The new feature
has 17 focused unit/widget tests. No live project was used.

Run `flutter analyze` and `flutter test` from `TheCode/`. Run `npm test` from
`test/firestore_rules/` (after `npm ci` if necessary).

For a real process boundary, start an Android emulator and run from `TheCode/`:

```powershell
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-tarteeb "powershell -NoProfile -File tool/verify_settings_relaunch.ps1"
```

The host script creates a unique fictional account in the write phase, verifies
server acknowledgement, retains the installation with `--no-uninstall`, invokes
Android `am force-stop`, and runs a separately
compiled read phase in a new process. The read phase does not sign in: it checks
restored native Auth, the Personal dashboard, dark theme and every saved form
value. It also creates another account, checks safe defaults and denied foreign
profile access, then returns to the first account. Both test accounts are deleted
after the read phase; profile fixtures remain only in the disposable emulator.
The phase test requires this runner and explicitly rejects live configuration.

## Manual verification scenario

1. Run a development build against the Auth/Firestore emulators. Register an
   account and choose Campus as its initial default.
2. Select Personal. Wait for the save indicator to finish. Open **Preferences**,
   choose Dark, enter `Africa/Cairo`, change the focus duration and switches, and
   save. Verify **Preferences saved.** appears.
3. Force-stop `com.tarteeb.tarteeb.dev` through Android settings or adb and relaunch
   the same build. Verify Personal and Dark restore and the form retains all
   confirmed values. The profile should retain `defaultMode: campus` and contain
   `lastMode: personal`.
4. Sign out and create another account. Verify it does not inherit the first
   account's theme, mode or focus values. Sign back into the first account without
   a deep link and verify its preferences return.
5. In a disposable emulator fixture only, omit optional preference values or
   individual focus fields. Relaunch and verify the documented defaults. Use the
   unit tests for identity-corruption cases; these must fail closed.
6. Disconnect networking during restore or save. Verify the error, retained draft
   and explicit retry after reconnecting. During a pending mode save, verify the
   old dashboard remains visible. Sign out during a pending request and verify
   its late result cannot restore the old account's UI.
7. Check narrow screens, large text, both themes, invalid numeric values and an
   unknown time zone. No invalid value should reach the repository.

This is a supplied manual scenario, separate from recorded automated checks.
Force-closing before a pending write is acknowledged may restore the last
confirmed settings; the UI does not label an unconfirmed write as saved.
