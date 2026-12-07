# FR-S18 — Firestore persistence and login restoration

Registered accounts persist profiles, tasks, courses, meetings, habits, completed
focus-session records and calendar events in Firestore. Signing out ends access;
it does not delete, archive, rewrite or copy those records. Signing back in restores
the private profile/preferences and creates fresh owner-bound repositories. Existing
dashboard, calendar and task view models then load confirmed server records.

## Boundaries and states

- The profile path is `users/{authenticatedUid}`. Record queries use only
  `users/{authenticatedUid}/{collection}`, with explicit `mode` and
  `archived == false` filters. No user enumeration or collection-group queries are
  used. Even local random-ID allocation now uses an owner-scoped collection path.
- `PlanningSession` represents one confirmed login. Its provider revokes it
  synchronously on logout/auth changes, before waiting for the Auth SDK. Repositories
  retained by old asynchronous work remain invalid even if the same UID logs in
  again. Provider disposal also revokes the session; a new login gets a new session.
- The composition root passes the session guard into both planning and task
  persistence. Guards run before/after reads and within transaction callbacks.
  A session ending after a possible commit produces an uncertain acknowledgement,
  never a false assertion that nothing was saved. Firestore rules still enforce
  access independently of these application guards.
- Existing typed document validation and same-owner/mode link checks remain in
  force. Writes complete only after server acknowledgement. No automatic write
  replay occurs. Archived records remain stored but do not return to active lists.
- Protected navigation clears the previous account's UI. Shared loading and
  `RepositoryError` widgets distinguish restoration in progress, unavailable service,
  unauthenticated access and a genuinely empty list. Recoverable reads offer Retry;
  stale completions cannot replace the newly authenticated account's list.

Firestore is authoritative for these records. Reads require server confirmation,
so an unavailable service displays an error rather than silently treating cached
or unavailable data as an empty account. The offline demo still uses fictional,
in-memory task data. Active focus timer state and device alarm intentions retain
their documented device-local, owner-scoped storage; they are not cloud planning
records or a cross-device timer/alarm synchronization feature.

Within an already confirmed login, dashboards may reuse a complete snapshot in
memory for 60 seconds and label it as saved data. Refresh/resume and acknowledged
mutations bypass it; logout clears and revokes it, including for a later login
with the same UID. This does not add offline login restoration or persistent
dashboard caching. See [dashboard performance](dashboard-performance.md).

## Automated verification

Run tests and builds sequentially from `TheCode/`:

```sh
flutter test test/features/shared/planning test/architecture test/app/data_restoration_test.dart
flutter analyze
flutter test
```

Start the local Auth/Firestore emulators (the installed CLI is under
`test/firestore_rules/node_modules/.bin/firebase`), then run:

```sh
flutter test integration_test/data_restoration_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json
```

The integration test refuses live Firebase configurations. It creates two disposable
emulator accounts, creates tasks through the actual form, seeds all other planning
record types, and compares confirmed fields and audit timestamps after logout/login
and whole-app recreation. It checks explicit mode filtering, retained archives,
owner isolation, and rejection of retained old read/write repositories after the
same user logs back in. Auth users are deleted at teardown; record fixtures remain
only in the disposable emulator until it stops.

Unit/widget tests cover immediate revocation, delayed/failed logout, spontaneous
auth loss, same-owner login, pending reads across account changes, and loading/error/
retry restoration states. A source-level guard rejects root collection and
collection-group access; server security tests remain the authority for access.

Verified on 2026-12-03: all 361 unit/widget tests pass and `flutter analyze` reports
no issues.
The Android development integration also passes on `Medium_Phone_API_37.0` with
local Auth/Firestore emulators (27 seconds of test execution after the build).
Changed-file formatting checks pass as well.

## Manual scenario

1. Use a Firebase-enabled build and sign in as A. In Campus create a task with a
   title, priority and due date; edit it and mark it completed. In Personal create
   another task. Save profile/theme/notification preferences as well.
2. Sign out. Verify the login screen replaces protected records and Back/deep links
   cannot reveal A's data. Sign back into A: both mode lists must show the exact saved
   values, completion status and derived counts in the appropriate mode.
3. Close and relaunch the app; verify profile and records restore. No reset, duplicate
   creation or onboarding overwrite should occur for the returning account.
4. Sign out of A and sign in as B. B must see only B's records, including when using
   an A record ID in a deep link. Create a B task, then return to A and verify A's
   records are unchanged and B's task is absent.
5. Delete/archive an A task; sign out and back in. It must stay absent from active
   lists. The archived Firestore document should still exist under A's path.
6. Interrupt connectivity while records load after login. Loading should become a
   retryable error, not an empty-success screen. Reconnect and Retry to restore the
   saved records. Profile restoration can similarly gate navigation until Retry.
7. Using the disposable emulator fixtures, repeat with courses, meetings, habits,
   focus-session records and calendar events; inspect only A's collection paths and
   confirm fields/timestamps remain after logout/login. The integration test automates
   this broader record-type check.

Actual OS force-stop/relaunch and manual connectivity checks remain manual;
the automated integration recreates the complete app/provider tree and reloads from
the Firestore server.
