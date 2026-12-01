# FR-S11 — Complete and reopen tasks

Both task lists have an accessible completion checkbox. Task details provide
**Mark complete** / **Reopen task**, alongside the existing status choices.
Completing sets `completed`; reopening sets pending (`toDo`, displayed as
**To do**). An in-progress task can also be completed. Reopening does not change
its title, notes, priority, deadline, interval, tags or course links.

## Persistence and interaction states

`TaskStatusViewModel` shares idle, pending, acknowledged and failed state between
controls for the same mode/task. Controls disable while a write is pending;
duplicate submissions are ignored. A pending operation remains guarded across
navigation. Failed writes keep the displayed task state and show safe inline
feedback; the user can retry explicitly. There is no automatic write replay.
Uncertain acknowledgements use the existing guidance to check the record first.

`TaskRepository.setTaskStatus` sets an explicit target status on the latest
record, making retries idempotent. The Firebase transaction reads from the bound
owner's path, checks active ownership and mode, rejects missing/archived records,
then changes only `status` and `updatedAt`. A repeated target status does not
rewrite the audit timestamp. Stale UI snapshots cannot overwrite newer edits.
The in-memory adapter implements the same status-only behavior for the demo.

After acknowledgement, `TaskActions` invalidates the affected mode's task list
and dashboard. Open, completed, due-today and overdue totals are recomputed from
saved records; linked upcoming activities also respect completion. Counts are
not incremented optimistically. Failed refreshes show the existing error/retry
state. The other mode's records and counts remain unchanged. Firebase status
persists across app recreation; the offline demo remains session-only.

Providers reset when the repository/account changes. A late response cannot
publish success or refresh data for the next account. Server rules remain the
ownership authority. No schema or rule migration is required.

## Derived overdue indicator

`TaskDeadline` supplies the same read-only rule to task-list/detail labels and
dashboard totals:

- Completed tasks are never shown as overdue.
- Timestamp deadlines are overdue strictly after their instant; equality is not
  overdue.
- Date-only deadlines become overdue after the entire due day in the account's
  time zone. They do not become late at the beginning of that day.
- Tasks without a deadline are not overdue. Archived records are excluded by
  repository queries and the dashboard calculator.

Reopening a task whose deadline has passed immediately derives **Overdue** again;
its original deadline is retained. No `overdue` field or status is stored.
The shared injectable clock recalculates labels/counts every minute and on app
resume, without writing records. Date-only labels wait for the account time zone
to load; the offline demo uses the device's local calendar date. Time-zone
preference changes also recalculate the indicator.

## Automated verification

From `TheCode/`:

```sh
flutter analyze
flutter test test/features/shared/tasks test/features/shared/dashboard test/app/task_completion_test.dart test/app/task_flow_test.dart test/app/repository_feedback_test.dart
```

Focused tests exercise completion/reopening, metadata preservation after newer
edits, explicit-target retries, missing/wrong-mode/deleted records, pending/error
states, duplicate prevention, expired sessions, late account responses, both mode dashboards and
account-local midnight without writes. Existing tests cover DST/time-zone
boundaries, completed/archived filtering, narrow screens and large text.

With local Firebase and Android emulators:

```sh
test/firestore_rules/node_modules/.bin/firebase emulators:start --only auth,firestore --project demo-tarteeb
flutter test integration_test/dashboard_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json
```

The shared FR-S07/S08/S10/S11 scenario refuses live Firebase projects. It completes
an overdue task from the list, checks dashboard totals after app recreation,
reopens it and verifies the original deadline and pending status persist. It
also checks Personal counts, status-only writes preserving another-device edits,
wrong-mode/archived rejection, stale sessions and cross-owner denial.

Verified on 2026-12-01: all 294 unit/widget tests passed with `flutter test`,
static analysis reported no issues, all changed Dart files passed the formatting
check, and the Android/Firebase emulator integration scenario passed. The manual
scenario below remains available for interactive verification.

## Manual verification scenario

1. Sign in as A on an emulator build. Create a Campus task due yesterday and a
   Personal task. Verify only the Campus task shows **Overdue** and contributes
   to Campus's open/overdue counts.
2. Check the Campus task's completion box. Verify it stays on the list, changes
   to Completed, loses the overdue label, and moves from open to completed in
   the Campus dashboard. Personal counts remain unchanged.
3. Relaunch. Open the completed task and choose **Reopen task**. Verify **To do**,
   the same deadline, the returning overdue label, and restored open/overdue
   counts. Relaunch again and verify reopening persisted.
4. Repeat complete/reopen for a Personal task. Confirm completing an in-progress
   task and reopening it returns it to To do; metadata remains intact.
5. Disconnect networking and attempt completion. While pending, controls disable
   and counts stay unchanged. After a failure, verify feedback and explicit
   retry after reconnecting. If acknowledgement is uncertain, refresh/check the
   task before retrying. Rapid repeated taps must not send duplicate writes.
6. Set a task's due date to today and the account's time zone as needed. It must
   not be overdue during that day. After local midnight, resume the app or wait
   for the minute tick. Verify **Overdue** appears while status stays To do or
   In progress; Firestore gains no overdue field.
7. Sign out and sign in as B. A's task ID must not be readable or mutable. Return
   to A and verify its persisted status. Check controls and feedback with a screen
   reader, a narrow display, large text, and both themes.

This manual scenario is supplied for interactive verification; screen-reader
listening is not claimed by automated widget checks.
