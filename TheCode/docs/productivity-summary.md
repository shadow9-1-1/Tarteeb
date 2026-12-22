# FR-S20 — Completed tasks and recorded focus time

[FR-P14](personal-summary.md) extends Personal reports with habit performance
and individual checked dates for recurring tasks. The completion timestamp
rules below apply to one-time tasks.

The Summary action in the app bar is available in both Campus and Personal workspaces. Select an inclusive
From/Through date range and choose Show summary. The view displays completed task
count, exact recorded focus time (hours/minutes/seconds), session count, and the
matching task/session lists. Last 7 days is the initial/default shortcut. Applied
dates are stored in the URL and survive detail/back navigation and URL reload.
New account startup follows the existing mode preferences; no report data is
stored in shared device preferences.

## Counting rules

- Count active tasks whose current status is Completed and whose `completedAt`
  falls within the selected calendar dates in the profile time zone. Deadlines,
  creation dates and last-edit timestamps are never used as completion dates.
- Completion is the most recent transition into Completed. Repeated completion
  and ordinary edits preserve it. Reopening clears it; completing again records
  a new timestamp. This summarizes currently completed tasks, not a completion
  event audit log. Archived tasks are excluded, consistently with other views.
- Sum saved focus sessions' `durationSeconds`, attributed to the local date of
  `endedAt`. A session spanning midnight belongs to its end date. Paused time and
  breaks are not inferred from wall-clock elapsed time. Running, unsaved and
  archived sessions are excluded. A receipt is counted once.
- Calendar midnight boundaries use IANA time zones, including DST. The upper
  boundary is the start of the day after Through, exclusively. Future ranges
  are allowed and may be empty. Both dates are required and must be valid,
  ordered YYYY-MM-DD dates.
- Older completed tasks have no reliable completion timestamp. They remain
  readable and editable and are shown as an undated excluded count. No migration
  invents dates from `updatedAt` or deadlines.

## Persistence and deployment

`completedAt` is an additive optional task field in schema v1. The Firestore
codec accepts old documents with no field. New completions use a server timestamp
in the same transaction as their status change. Both the general owner document
store (including assignment creation) and the task repository implement this.
The in-memory preview uses an injectable clock and retains its existing
session-only task lifetime. Its focus records use the existing owner/namespace
preferences repository.

**Deploy the updated Firestore rules with this app change.** They validate the
new field, require the server write time for new completions, prevent changing a
completion date during ordinary edits, and require it to clear on reopening.
Existing completed records without dates remain supported. Old clients that
complete tasks without the new timestamp will be rejected by the new rules;
coordinate the app/rules release. No index or bulk data migration is needed.
No production rules are deployed as part of this source change.

The summary repository reads only the authenticated owner's profile, tasks and
focus receipts for the requested mode, using existing server-confirmed paged
reads. The view model recalculates locally when dates or time-zone preferences
change; acknowledged planning revisions, explicit Refresh and app resume reload
the source records. Owner replacement discards late previous-account responses.
Loading, error/retry, empty, legacy-undated and invalid-form states are explicit.
Invalid drafts keep the previously applied report. A failed read never becomes
a successful zero total or a partial report.

## Automated checks

Verified on 2026-12-17: static analysis reported no issues; all 660 Flutter
unit/widget tests and all 60 Firestore rules tests passed. The FR-S20 Android
integration scenario passed against local Auth/Firestore emulators. The older
schema integration assertion was updated for the additive completion field;
that separate integration suite was not rerun.

Run from `TheCode`:

```powershell
flutter --no-version-check analyze --no-pub
flutter --no-version-check test --no-pub
cd test/firestore_rules
npm test
cd ../..
test/firestore_rules/node_modules/.bin/firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter --no-version-check test integration_test/productivity_summary_test.dart --no-pub -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

Focused tests live in `test/features/shared/summary/` and
`test/app/summary_test.dart`. They cover inclusive dates and DST, exact recorded
seconds, legacy data, status transitions and retries, codec compatibility,
owner/mode isolation, stale responses, revision refresh, route restoration,
invalid drafts, empty/error states, and narrow layouts with enlarged text.
Rules tests exercise server timestamps and immutable completion dates. The
Android scenario uses real local Auth/Firestore emulators and production app
composition, including all completion write paths, reopen/recomplete, persisted
focus receipts, app recreation, navigation and a second account.

## Manual verification scenario

1. Run the emulator-configured development app and sign in. In Campus, complete
   a task today, create another task directly as Completed, and leave one open.
   Record a focus session; pause it briefly before completing/saving it.
2. Open Summary and select today's date for both bounds. Confirm two completed
   tasks and the saved focus duration, excluding paused time and the open task.
   Select yesterday: today's completions must disappear even if due yesterday.
3. Rename a completed task, return and refresh: its completion date must remain
   unchanged. Reopen it: the count falls. Complete again: the count returns using
   the new completion date. Check the same behavior through the task editor.
4. Open a listed task and use Back. Reload the same summary URL or reopen its
   deep link after restarting. Confirm the selected dates and persisted totals.
   Switch to Personal and verify only Personal completions/sessions appear.
5. Enter an impossible date, a blank date and a reversed range. Each must show
   validation while retaining the applied summary. Choose an empty/future range
   and verify zero totals and a clear empty state. Check Last 7 days.
6. With fixture data, check an overnight focus session is counted on its end
   date, and an older completed task without `completedAt` is reported as undated.
   Change the profile time zone and verify date-boundary records move correctly.
7. Stop Firestore and refresh: expect an error with Retry rather than zero
   totals. Restart and retry. Sign in as another account and confirm the first
   owner's activity is absent. Repeat on a narrow screen at enlarged text size.

This manual scenario is separate from automated verification.
