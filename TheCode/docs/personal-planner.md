# FR-P03 — Arrange tasks in a daily and weekly planner

Open **Open planner** from the Personal dashboard at `/personal/planner`.
Both Firebase and demo builds use actual task records. The former read-only
planner preview is replaced by an interactive Day/Week planner. The planner also shows
[standalone calendar time blocks](personal-time-blocks.md) alongside tasks.

## Behavior

- Day shows the selected calendar date. Week shows Monday through Sunday,
  including empty days. Previous/next, Today and Go to date support past and
  future planning. Selection survives navigation within the running app and
  resets when the task repository/account changes. A fresh app starts on today.
- **Unplanned tasks** contains open Personal tasks without a schedule, even
  when they already have a deadline. **Schedule** assigns a start/end date and
  time; **Reschedule** changes that block. A block may span multiple days.
- Scheduled tasks appear chronologically on every overlapping day, including
  completed tasks for historical context. Equal starts sort by stable task ID.
  A block ending at midnight is absent from the following day. Summary counts
  count distinct scheduled tasks, not duplicated overnight appearances.
- [Conflict warnings](personal-conflicts.md) identify overlapping tasks and
  calendar blocks. Keeping both is allowed. Warnings do not
  cause automatic moves, splits or changes to another task.
- **Remove time block** requires confirmation and clears the schedule while
  keeping the task, deadline, status and checklist. Open tasks return to the
  unplanned list; completed tasks remain accessible through All Personal tasks.
- Deadlines remain independent of scheduling. The daily dashboard shows tasks
  due or scheduled today, so a future deadline does not hide today's work block.
  The shared Calendar retains its documented deadline-first projection.
- View task opens task details. Add task and All Personal tasks provide access
  to task creation and tasks scheduled outside the currently selected period.

## Dates, states and isolation

The planner displays and parses time in the account's IANA timezone, explicitly
shown on the page and scheduling form. The session-only demo uses UTC. Saved
instants are UTC; changing the profile timezone changes their display, not their
saved instant. Task deadlines that contain only a date retain their literal date.

Inputs require exact valid Gregorian dates (`YYYY-MM-DD`) and 24-hour times
(`HH:mm`), years 0001–9999, and an end later than the start. Past dates and leap
days are supported. Nonexistent daylight-saving wall times are rejected.
Repeated fall-back times use the timezone library's deterministic occurrence;
an unchanged edit preserves the exact existing instants, including seconds and
the saved occurrence of an ambiguous time. Day boundaries use calendar components
in the profile timezone, avoiding assumptions that every day lasts 24 hours.

Loading, empty, safe error and explicit refresh/retry states are provided.
Invalid form fields do not write. Saving disables inputs and duplicate actions;
failures retain the draft and previous acknowledged plan. Save plan retries the
same explicit interval. Cancelling a changed draft requires discard confirmation.
The form supports keyboard scrolling, narrow displays and large text. App resume,
Refresh planner and successful task mutations refresh the projection. There is
no subscription to another device's changes; refresh to retrieve them.

The planner exposes only Personal tasks. The repository independently rejects
wrong-mode, missing, archived and stale-session targets. Previous-account reads
and write feedback cannot replace the current account's view.

## Persistence and concurrency

No new Firestore fields, collections, rules or migrations are required. The
planner uses existing `startsAt` and `endsAt` fields under
`users/{uid}/tasks/{taskId}`. `setPersonalSchedule` reads the latest owner-bound
record in a transaction and writes only both endpoints and `updatedAt`. Other
clients' task notes, title, deadline, checklist and status remain intact.
Concurrent schedule changes use the last successfully committed explicit
schedule. Repeating an identical schedule/removal is idempotent. Authenticated
Firebase builds await server acknowledgement; demo changes remain session-only.

## Automated verification

From `TheCode/`:

```sh
flutter analyze
flutter test
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/personal_planner_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

Focused tests are `test/features/personal/personal_planner_test.dart` and
`personal_planner_widget_test.dart`. They cover date/time rules, overnight and
midnight boundaries, leap dates, timezone changes, DST gaps/folds, year limits,
mode filtering, stable ordering, immutable projections, overlap notices,
preserved metadata, idempotent removal, provider invalidation/account replacement,
form validation, pending/error/retry/discard states and light/dark layouts at 3x text.

The Android integration test uses synthetic local emulator accounts and refuses
live Firebase configuration. It schedules and reschedules through the UI in
Africa/Cairo, reads the committed UTC values, recreates the app, checks the daily
dashboard and weekly view, removes the schedule, and verifies mode/account
isolation and preservation of another client's notes.

## Verification results — 2026-12-04

- Full `flutter test` suite: **480 tests passed**.
- Final focused planner widget rerun: **7 tests passed**, including the exact
  saved DST-fold instants and rejecting an old form after an account change.
- `flutter analyze`: **no issues**.
- Android API 37 / local Auth and Firestore integration: **passed**. Explicit
  server reads confirmed UTC timestamps, retained deadlines/checklist/remote
  notes, removal persistence and owner/mode isolation after app recreation.
- Diff whitespace check passed. No live app or Firebase deployment was performed.

## Manual verification scenario

1. In a Firebase emulator build, sign in and select Personal. Set the profile
   timezone to Africa/Cairo. Create a task with a deadline next week and a
   checklist; leave its schedule empty.
2. Open planner. Verify the task is unplanned. Select Schedule, enter today's
   date and 09:00–08:00, then Save plan. Verify the end-time error and no change.
   Correct the end to 10:00 and save. Verify the task appears today at 09:00–10:00
   with its original deadline and checklist progress.
3. Switch to Week. Verify seven dated groups, chronological placement and empty
   days. Schedule another task during the same hour; both should show overlap
   notices without moving either task. Try an overnight block ending at midnight.
4. Reschedule the first task to tomorrow. Verify it leaves today's planner and
   appears tomorrow; the deadline stays unchanged. Navigate away/back and restart
   the app, then browse to tomorrow and verify the saved block remains.
5. Change the profile timezone and verify local display shifts while server UTC
   endpoints remain unchanged. Try a nonexistent DST wall time in a zone that
   observes DST; saving should be blocked with a field error.
6. Change a form field and cancel. Verify Keep editing retains the draft and
   Discard changes leaves saved data untouched. Interrupt the emulator service
   during a save; verify clear failure feedback and retained input. Restore the
   service and retry. Repeated taps while saving must not duplicate work.
7. Modify task notes/checklist from another client while a scheduling form is
   open. Save the schedule and verify the newer fields remain. Remove the time
   block, first cancelling confirmation, then confirming. The task should return
   to Unplanned tasks with its deadline and checklist intact, including on reload.
8. Switch to Campus and then to another account. Verify the Personal task and
   planner actions are absent from Campus and private to the original account.
   Repeat key actions with dark theme and large text on a narrow display.

This scenario is supplied for manual QA; it is separate from the automated runs.
