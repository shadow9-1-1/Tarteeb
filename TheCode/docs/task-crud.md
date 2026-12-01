# FR-S08 — Own task lifecycle

Campus and Personal share the task list, detail screen and editor. Users can
create, read, edit and delete tasks with a title, status, priority and optional
due date. Blank titles, titles longer than 160 characters, notes longer than
10000 characters and invalid calendar dates are rejected. Past dates are valid.

The due-date field accepts YYYY-MM-DD or a calendar selection. Clearing it removes
the deadline. Date-only values are stored as `dueDate`, without a UTC conversion.
Existing timestamp deadlines (`dueAt`) display in device-local time and survive
unrelated edits. Changing their date replaces the timestamp with a date-only
deadline. Status changes preserve dates. The existing dashboard interprets
date-only deadlines in the account's time zone.

`TaskActions` is the shared mutation layer; Riverpod providers expose loading,
error, missing and loaded states. Forms retain failed drafts, prevent duplicate
submissions and confirm discarded changes. Deletion requires confirmation,
disables actions while pending and supports retry after failure. Success refreshes
only the affected mode, including its dashboard. The reusable date editor and
shared list/detail components support both modes and scroll at large text sizes.

## Persistence and isolation

Firebase repositories are bound to the authenticated owner and rebuilt at session
boundaries. Paths remain under `users/{uid}/tasks`; mode queries explicitly filter
`mode` and `archived == false`. IDs and titles never determine mode. Updates and
deletions transactionally reject missing, archived and wrong-mode records, check
the active account and await server acknowledgement. Other task metadata remains
intact. Server security rules enforce ownership.

Delete uses the established soft-delete policy: it sets `archived: true` and
updates the audit timestamp. Deleted tasks disappear from lists, details and
dashboards, remain hidden after relaunch and cannot be edited through task CRUD.
Stored records are retained; this feature does not provide permanent erasure or
restore. No schema or security-rule migration is needed. The offline development
demo implements the same visible lifecycle in session-only memory.

## Automated verification

From `TheCode/`:

```sh
flutter analyze
flutter test test/features/shared/tasks test/app/task_flow_test.dart test/app/repository_feedback_test.dart test/features/shared/planning/data/document_codec_test.dart
```

Coverage includes validation, leap days and past dates, date update/removal,
timestamp preservation, mode separation, immutable snapshots, missing/deleted
records, successful mutation invalidation, confirmation/cancel, failure/retry,
duplicate-write prevention and 320-pixel layouts with 3x text in both themes.

With local Firebase Auth/Firestore and an Android emulator running:

```sh
test/firestore_rules/node_modules/.bin/firebase emulators:start --only auth,firestore --project demo-tarteeb
flutter test integration_test/dashboard_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json
```

The shared FR-S07/S08 integration scenario refuses live Firebase projects. It
checks server-backed create/read/update/delete, due dates after app recreation,
archival persistence, dashboard refresh, preserved scheduling/link metadata,
wrong-mode mutation rejection, stale-session rejection and cross-owner denial.

Verified on 2026-12-01: static analysis reported no issues; all 55 focused
unit/widget tests passed across the focused run and final calendar/codec rerun.
The Android FR-S07/S08 integration scenario passed against local Auth and
Firestore emulators. Formatting and `git diff --check` passed. The manual
scenario below is supplied for interactive verification, not recorded as a
separate manual test run.

## Manual verification scenario

1. Run a Firebase emulator build. Sign in as account A, choose Campus and open
   **Tasks → New task**. Submit a blank title and an invalid date such as
   `2026-02-30`; verify inline validation and no record created.
2. Create a task with a title, High priority, In progress status and a date chosen
   with the calendar. Verify all fields in the list and details. Relaunch and
   verify the task and due date persist.
3. Edit title, priority, status and date. Try a past date, then clear the date.
   Verify each saved change in details/list and dashboard counts. Change only
   the date and cancel; confirm **Keep editing** retains it and **Discard changes**
   preserves the saved record.
4. Switch to Personal, create a same-title task and verify each mode lists only
   its own task. Open a Campus task ID under a Personal route; expect **Task not
   found**.
5. Open a task and choose **Delete task**. Cancel once, then confirm. Verify it
   disappears from the list and dashboard. Relaunch and open its old detail/edit
   links; expect **Task not found**. The other mode's task remains.
6. Disconnect networking during a save/delete. Verify pending controls prevent
   duplicate submissions, failures show safe feedback, and unsaved input remains.
   Reconnect and retry. If acknowledgement is uncertain, refresh before retrying.
7. Sign out and sign in as B. Verify A's tasks cannot be listed, opened, edited or
   deleted. Return to A and verify A's surviving tasks remain.
8. Repeat with large system text, both themes and a narrow display; fields,
   validation, calendar selection and confirmation controls remain reachable.
