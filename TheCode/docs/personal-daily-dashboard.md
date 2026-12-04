# FR-P01 — Personal daily dashboard

The signed-in Personal home (`/personal`) shows a deterministic daily projection
of the owner's saved tasks, calendar events and habit actions. It uses the
existing owner-scoped planning repositories and Firestore rules; no migration,
daily snapshot, habit log or duplicated storage is introduced. Firebase-disabled
builds retain the explicitly labelled Phase 1 sample preview.

## Daily behavior

- The profile's IANA time zone defines today's date and midnight boundaries.
  A local day can be 23 or 25 hours. The next midnight is exclusive.
- **Today's tasks** includes active Personal tasks due today, scheduled across
  any part of today, or linked to a calendar block today. A future deadline does
  not hide a task scheduled today. Each task appears once, and completed tasks
  remain visible with their status. The completion fraction refers to tasks
  belonging to today, not the date on which completion was recorded.
- **Earlier overdue tasks** contains unfinished overdue tasks not already in
  today's list. Timestamp deadlines can become overdue during today; date-only
  deadlines become overdue after their due date. Tasks without dates remain
  accessible through **Personal tasks** and contribute to the open-task count.
- **Today's events** includes all saved Personal events intersecting today,
  including ended and overnight events. Status is Ended, Ongoing or Upcoming.
  Linked events require an active Personal task or habit; a completed task is
  still a valid historical link. Separate saved time blocks remain separate
  events, with an **Open linked task** action where applicable.
- **Today's habit actions** follows each habit's own start date, selected
  weekdays and IANA time zone, visibly labelled per action. Untimed habits and
  habits whose reminder has elapsed remain visible. A nonexistent daylight-saving
  reminder is labelled as skipped but does not remove the action. Repeated wall
  times produce one action. Archived or not-yet-started habits are excluded.
- All daily lists are complete, without the seven-day preview's six-row limit.
  Ordering is deterministic. The existing summary cards retain their meaning:
  open/completed task counts span all dates, while due-today, habit and focus
  counts are date-sensitive. **Upcoming activity** opens the seven-day view.

FR-P01 displays scheduled actions. Habit creation (FR-P06), completion/streaks
(FR-P07) and reusable routines (FR-P11) remain separate SRS features. This screen
does not invent completion checkboxes or streak values without persisted logs.
**Add task** uses the existing validated task form; task cards open the existing
detail screen for edit, completion/reopen and deletion.

## Refresh and interaction states

Initial reads and refreshes show loading, failures show a safe error and explicit
**Retry**, and each daily section has an empty state. Failed reads never show
zero counts as a successful result. **Refresh** and app resume reread saved data;
acknowledged mutations invalidate the Personal projection. The shared minute
clock recomputes the date and event status without extra storage reads. Time zone
preference changes also recompute the projection. Navigation/recreation reloads
the same saved records. Other-device changes appear on refresh.

Campus keeps its existing dashboard. Mode filtering, repository owner validation,
session invalidation and existing Firestore owner rules prevent cross-mode or
cross-account records from appearing. A late previous-account response cannot
replace the current account's daily projection.

## Automated verification

From `TheCode/`:

```sh
flutter analyze
flutter test test/features/personal test/features/shared/dashboard test/architecture test/app/personal_test.dart
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/personal_day_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

Unit tests cover daily inclusion, completed and overdue tasks, event overlap and
link validity, mode/archive filtering, untimed/elapsed habits, habit start dates,
different time zones, midnight, DST gaps and 23/25-hour days, stable ordering and
immutable results. Provider/widget tests cover saved-record restoration,
invalidation, account changes/late responses, timezone changes, loading/retry,
refresh failure, empty states, navigation, clock/resume behavior, and 320px layouts
at 3x text scale in light/dark themes.

The native integration scenario refuses live Firebase configuration, creates
synthetic accounts and saved Personal tasks/events/habits, opens the real app,
completes a task, creates another via the validated form, recreates the app,
checks next-day rollover and verifies Campus/account isolation.

Verified on 2026-12-04: `flutter analyze` reported no issues; all 53 focused and
related unit/widget/architecture tests passed; the FR-P01 native integration
scenario passed on Android `emulator-5554` against local Auth/Firestore emulators.
Dart formatting and `git diff --check` passed. The manual scenario below is
provided for repeatable human verification; it was not separately executed.

## Manual verification scenario

1. Start Auth/Firestore emulators and the Firebase-enabled development app. Sign
   in with a test account and select Personal. Set the profile time zone to your
   local IANA zone. Verify the heading date and zone.
2. Use **Add task**. Submit an empty title and confirm validation. Create one
   task due today, one due tomorrow and one due yesterday. Create a task with a
   future deadline and a scheduled interval today. Verify today's two tasks,
   the separate earlier-overdue task and absence of tomorrow's unscheduled task.
3. In the local Firestore emulator UI, populate this test owner's
   `calendarEvents` and `habits` using the existing schema in
   [firestore-schema.md](schema/firestore-schema.md), or the equivalent records
   in `integration_test/personal_day_test.dart` with dates adjusted to today.
   Add a morning event that already ended, an overnight event crossing today,
   a habit scheduled today without a reminder, a habit with an elapsed morning
   reminder, an archived habit and a habit scheduled for another weekday.
4. Tap **Refresh**. Both events and both active habits should appear. The ended
   event says **Ended**, the untimed habit says **No reminder**, and the archived
   and off-day habits are absent. Scroll through all sections.
5. Open today's task, mark it complete, then return home. It remains in today's
   list with **Completed**, and the daily completion fraction updates. Restart
   the app and confirm the same task status, events and habits are restored.
6. Switch to Campus and back. Personal records must not appear in Campus.
   Sign out and use a second account; the first account's records must be absent.
7. Stop the Firestore emulator and tap **Refresh**. Confirm an error rather than
   empty results; restart it and tap **Retry**. Verify records reappear.
8. Across local midnight (or using the integration scenario's injected clock),
   confirm the date changes, tomorrow's task enters today's list, yesterday's
   unfinished task moves to earlier overdue, and events/habits follow the new
   day. Repeat with large text and dark theme to check scrolling and readability.
