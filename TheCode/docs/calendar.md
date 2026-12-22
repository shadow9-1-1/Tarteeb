# FR-S12 — Daily, weekly and monthly calendars

Open **Calendar** in the workspace header in either mode. The protected routes
are `/campus/calendar` and `/personal/calendar`; sign-in preserves these deep
links. Day, Week and Month share one deterministic projection. Weeks run Monday
through Sunday. Previous/next, Today and Go to date preserve the selected view;
month navigation clamps dates such as January 31 to the last day of February.
Dates outside years 0001–9999 cannot be selected.

Day and week show complete agendas grouped by date. Month shows a seven-column
grid plus event details on wider screens. Narrow screens and large text use a
month agenda with all dates and events, avoiding clipped titles. Headers,
selected view chips, period announcements, button tooltips and full-date day
labels supply accessibility semantics.

## Eligible records

The SRS does not enumerate eligibility. This feature follows the existing live
dashboard policy using the persisted planning models:

- Active, incomplete tasks in the selected explicit mode: date-only or timestamp
  deadline, otherwise their scheduled start/end interval. As on the dashboard,
  a task with both a deadline and interval contributes its deadline.
- Campus meetings whose course remains active, on matching weekdays within
  their inclusive validity dates.
- Personal habit reminders with a configured time, matching weekday and start
  date. Untimed habits do not invent scheduled events.
- Active calendar blocks in the selected mode. Linked entries require an active
  source in the same mode. An explicit block replaces the identical generated
  source occurrence; a separate block and deadline remain separate events.

Undated tasks, completed/archived tasks, archived sources, missing-source blocks,
other-mode records and focus-history records are excluded. Past eligible records
remain visible when browsing history; there is no upcoming-only cutoff.

## Dates and time zones

Date-only deadlines retain the literal saved calendar date and appear as
**All day**. They are never converted into UTC instants. Timed records display in
the account's IANA timezone; preferences recalculate the current selected period
without changing any record. The timezone is displayed above the view controls.
When a range crosses an offset change, both endpoints include their UTC
offsets. For example, a ten-minute event in New York can run from 01:55
UTC-04:00 to 01:05 UTC-05:00 during the autumn clock change.

Intervals are start-inclusive/end-exclusive. Overnight blocks appear on each
overlapping date; a block ending exactly at midnight is absent from the next
day. All-day entries sort first, then timed entries by start and stable identity.
Recurring meetings/reminders are expanded in their own saved timezone, then
placed in the account timezone. Nonexistent DST wall times are skipped;
ambiguous fall-back times use the timezone library's deterministic occurrence.
Calendar component arithmetic avoids adding 24 hours to local-midnight instants.

## Architecture, persistence and states

`CalendarRepository` reads an immutable `PlanningRecords` snapshot, shared with
the dashboard through its compatible `DashboardRecords` alias. The Firebase
adapter reuses the owner-bound snapshot reader and existing server-read policy.
Ownership is checked at the repository and view-model boundaries. Repository
replacement resets calendar selection and discards previous-account responses.
No new collection, schema migration or security-rule change is needed.

The offline demo projects session tasks, habits and time blocks in UTC.
Campus also includes its sample timetable and exams. Both modes offer
[Find free time](free-intervals.md) for a selected date and local hours.
Firebase builds project the signed-in user's persisted tasks,
meetings, reminders and blocks. The calendar does not create sample records or
write derived events. Personal users can
[create standalone time blocks](personal-time-blocks.md) from Calendar or
the planner.

`CalendarViewModel` holds the selected calendar date and period. The records and
page providers expose loading, data, empty and safe error states with explicit
retry. View/date changes reuse the snapshot. Successful planning/task mutations
invalidate the affected mode, and Refresh calendar, mode re-entry and app resume
request fresh records. Preferences recompute placement immediately. There is no
live subscription to another device's changes; use Refresh or resume the app.

## Automated verification

Verified on 2026-12-03: all **311 unit/widget tests passed**, the Android/Firebase
emulator integration scenario passed, static analysis reported no issues, and
formatting and diff whitespace checks passed.

Run sequentially from `TheCode/`:

```sh
flutter analyze
flutter test
```

Focused tests live in `test/features/shared/calendar/` and
`test/app/calendar_navigation_test.dart`. They cover parity across views,
literal date preservation across extreme timezone offsets, overnight and
midnight boundaries, recurring eligibility and DST, linked duplicates, leap
years, navigation limits, mode filtering, ownership, late account responses,
refresh after mutation, loading/error/retry/empty states, guarded routes and
narrow/wide layouts at normal and 3× text scale.

With local Firebase and Android emulators:

```sh
test/firestore_rules/node_modules/.bin/firebase emulators:start --only auth,firestore --project demo-tarteeb
flutter test integration_test/calendar_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json
```

The integration scenario refuses live Firebase projects. It seeds fictional
owner-scoped tasks, meetings, habits and blocks, checks all three views, persists
a timezone preference, recreates the app, verifies the date-only deadline has
not changed in Firestore, and checks stale-session and cross-owner rejection.

## Manual verification scenario

Both calendars also expose the independent [FR-I05 public holiday lookup](public-holidays.md).
Its loading and fallback states never gate calendar records or task creation.

1. Sign in as A. Create a Campus task with a date-only deadline and a Personal
   task on the same date. Open Calendar from Campus and choose Go to date.
   Confirm only the Campus task appears in Day, Week and Month on that date.
2. Navigate across month/year boundaries, including February in a leap year.
   Cancel Go to date and verify the current period stays unchanged. Choose Today.
3. In an emulator containing the integration fixtures, inspect the overnight
   block on both overlapping days and the meeting on its eligible Thursdays.
   Switch to Personal and verify its reminder and block without Campus records.
4. Set the account timezone to Pacific/Honolulu, then Pacific/Kiritimati. Return
   to the same chosen calendar date. The all-day deadline must remain there;
   timestamp events may move to a neighboring date. Relaunch and repeat.
5. Complete the dated task, reopen Calendar and verify it disappears. Reopen the
   task and confirm it returns. Archive/delete it and verify it disappears.
6. Disconnect networking and refresh. Confirm a safe error with retry rather
   than an empty success. Reconnect and retry. An actually empty period must
   retain working navigation and show the empty message.
7. Sign out and sign in as B. Neither calendar may display A's records. Return
   to A and verify persisted dates/times. Check date labels and controls with a
   screen reader, dark mode, a narrow screen and enlarged text.

This scenario is supplied for interactive verification; automated semantics and
layout checks do not claim manual screen-reader listening.
