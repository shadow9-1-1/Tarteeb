# FR-S07 — Mode dashboards and summary counts

Firebase-enabled builds read the signed-in owner's saved planning records for
Campus or Personal. Firebase-disabled development keeps the fictional Phase 1
demo. No schema migration or security-rule change is required.

Personal home now uses the [FR-P01 daily dashboard](personal-daily-dashboard.md).
Its full-day lists retain elapsed events, completed daily tasks and untimed habit
actions. The seven-day upcoming rules below still apply to Campus and the
Personal upcoming/planner views.

## Behavior

- Both modes show open, completed, due-today and overdue task counts. Archived
  tasks are excluded. Open includes unscheduled tasks and in-progress tasks;
  completed counts all active completed tasks, without a date limit.
- Campus additionally shows active courses and class occurrences in the upcoming
  window. Classes require an active course and an inclusive valid date range.
- Personal additionally shows habits scheduled today (in each habit's time zone)
  and completed focus minutes today. A habit count is a schedule count, not a
  completion or streak. Focus seconds are summed then rounded down to minutes;
  a session belongs to the profile-local date on which it ended.
- Upcoming activity runs from now until midnight seven calendar dates after
  today in the profile's time zone. Ongoing intervals and today's all-day task
  deadlines remain visible. Completed and archived tasks do not appear.
  Date-only deadlines become overdue at the following profile-local midnight;
  timestamp deadlines become overdue strictly after their instant.
- Meeting and habit recurrences use their own IANA time zones. Nonexistent DST
  wall times are skipped; repeated wall times yield one occurrence. Habits with
  no reminder time contribute to the scheduled-today count without inventing a
  timed activity. Explicit calendar entries replace a matching source occurrence
  at the same instant. Entries linked to missing, archived, completed, or
  wrong-mode sources are hidden.
- Activities sort by instant and stable identity. The dashboard previews six;
  **View all** opens the full window. Task activities open the correct mode's
  task detail, and class activities open their course. Campus course/class/
  deadline sections and the Personal planner use the same live data.

The existing task form now creates and edits owner-scoped Firestore tasks in
Firebase builds. Saves await server acknowledgment; status/title/notes/priority
edits preserve existing dates, tags, estimates and course links. Task title and
notes validation match the persisted schema. Task scheduling, course creation,
habit editing and focus timing remain their respective feature scopes; this
dashboard reads their existing planning repository records.

## Refresh, errors and isolation

`PlanningDashboardRepository` aggregates the owner's profile and selected mode's
task, calendar, focus, and course/meeting or habit collections. Reads require
server confirmation. Any failed collection read produces an error with safe
feedback; it never becomes a misleading zero total. The UI provides loading,
empty, error, explicit refresh/retry, and missing-course states.

Acknowledged planning and task mutations invalidate the affected mode. A minute
clock recalculates time boundaries without rereading storage. Mode selection
can reuse a complete server-confirmed snapshot for up to 60 seconds in the same
login; the UI labels this “Saved dashboard · Refresh for latest changes.”
App resume and **Refresh** bypass that cache; other-device edits become visible
on a fresh read. A failed refresh shows the error, never an older snapshot.
There is no background realtime listener or persistent offline dashboard cache.
See [performance measurements and cache policy](dashboard-performance.md).

Repositories are rebuilt at session boundaries. Reads/writes check the bound
owner, paths remain under `users/{authenticatedUid}`, and Firestore rules enforce
owner and mode/link integrity. Logout removes protected UI. Late reads and stale
task repository references cannot expose or mutate the next account's data.

## Automated verification

From `TheCode/`:

```sh
flutter analyze
flutter test
```

Focused tests are in `test/features/shared/dashboard/`. They cover boundaries,
time zones/DST, stable ordering, deduplication, immutable data, failures, owner
changes, mutation acknowledgment, recreation, clock ticks, retry, navigation,
and 320-pixel screens with 3x text in light and dark themes.

Start the local Firebase emulators and an Android emulator, then run:

```sh
test/firestore_rules/node_modules/.bin/firebase emulators:start --only auth,firestore --project demo-tarteeb
flutter test integration_test/dashboard_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json
```

The Android test refuses live Firebase projects. It creates two fictional
accounts and deterministic persisted records, checks both dashboards, completes
a scheduled task through the UI, verifies preserved metadata, creates a task,
recreates the app, and checks logout, wrong-mode links and cross-owner denial.

Verification on 2026-12-01: static analysis was clean; the full unit/widget suite
passed 271 tests, followed by focused coverage for the final input limits and
offline entry. The Android emulator integration test passed against local Auth
and Firestore, including server-confirmed task metadata preservation and app
recreation. The manual scenario below is provided for interactive verification.

## Manual verification scenario

1. Run an emulator build using `config/emulator.json`. Register account A, choose
   Campus, and verify loading settles to zero counts and **Nothing upcoming**.
2. Open **Campus tasks → New task**. Submit a blank title (rejected), then create
   a valid task. Return to Campus: open tasks is 1. Mark it Completed in details:
   open is 0 and completed is 1. Reopen the app: the values remain.
3. Switch to Personal, create a task, and verify Personal open is 1 while Campus
   remains 0. Force-stop and relaunch: the last selected mode and saved counts
   return. Confirm the task appears in the correct task list.
4. For scheduled data, use the emulator's Firestore UI with the existing
   [schema examples](schema/firestore-schema.md), or the integration test's
   fixture setup. Add an incomplete due-today task, an overdue task, a valid
   course/meeting, a Personal habit with a reminder, a Personal calendar entry,
   and a completed focus session under A's UID. Use the current date/time and
   valid same-owner links. Press **Refresh**. Verify the definitions above and
   correct ordering; no Personal record appears in Campus or vice versa.
5. Mark a scheduled task complete and confirm its deadline disappears. Edit
   its title/notes and inspect Firestore: schedule and course links remain.
   Add more than six upcoming records and use **View all**; every entry is
   reachable and a task opens its own mode's details.
6. Disconnect networking and press **Refresh**. Wait for the read timeout and
   verify safe error feedback instead of zero counts. Reconnect and retry.
   Set 3x system text and test both themes: content wraps and scrolls.
7. Sign out, register B, and verify empty private dashboards. A's task deep link
   must show **Task not found** for B. Sign back in as A and verify A's saved
   records and selected mode return.
