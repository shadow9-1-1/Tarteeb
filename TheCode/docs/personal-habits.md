# FR-P06 — Habit frequency, weekdays and reminder time

Open **Habits** from the Personal dashboard (`/personal/habits`). The protected
route restores after sign-in and is available only in the Personal workspace.
Create a habit, edit its schedule, or archive it from the editing form.

Dated completion and scheduled-day streaks are covered by [FR-P07](personal-habit-completion.md).

## Frequency and dates

The form supports **Daily**, **Weekly** and **Selected weekdays** using the
existing weekday schedule. See [FR-P12](personal-repeats.md) for task and
habit repeat behavior.

- Weekly selects one weekday and starts on or after the chosen start date.
- Schedules with one selected day reopen as Weekly.
- Daily saves weekdays 1–7 (Monday–Sunday).
- Selected weekdays requires one or more distinct days. The saved frequency
  is displayed as the number of selected days each week, with the day names.
  Selecting all seven days canonicalizes to Daily on reopening.
- The required start date is inclusive. Past dates are allowed; upcoming
  previews begin at today in the habit's timezone or the future start date.
- Optional reminder time accepts strict 24-hour `HH:mm`, including 00:00 and
  23:59. Clearing it saves `null`; the habit still occurs on its selected days.
- A validated IANA timezone defaults to the account timezone (UTC in the demo).
  Existing habits retain their saved timezone when account preferences change.
  Explicitly editing the habit's timezone moves future reminders to that zone.

The form and each saved card preview seven scheduled dates. Leap days and year
boundaries use calendar arithmetic. On a daylight-saving gap, the habit date
remains scheduled while its nonexistent reminder time is skipped and labelled.
Repeated fall-back times use the timezone library's deterministic occurrence.
Previewing a schedule never creates completion records or changes a streak.

The live daily dashboard includes timed and untimed habits on the matching
dates. Timed habits also appear in the existing Personal calendar and upcoming
views. The offline demo uses session-only habit storage and projects those
records into its calendar; its legacy sample dashboard remains a preview.

## Reminder delivery

The saved reminder time is part of the owner-scoped habit schedule. Device
notifications remain explicit per dated occurrence, consistent with FR-S13:
expand **Next scheduled days**, then use **Save reminder** for a future timed
occurrence. The default is **At the event time**. Notification preferences,
device support and OS permission determine delivery; saving a habit alone does
not claim that an OS alarm has been scheduled.

After an acknowledged edit or archive, the existing reminder controller
cancels and reconciles Personal alarms. It moves previously selected occurrence
alarms when the reminder time changes, and removes alarms for weekdays that no
longer occur, cleared reminder times, or archived habits. Permission failures
do not erase the saved habit.

## Persistence, concurrency and states

Firebase builds persist `HabitDocument` at `users/{uid}/habits/{id}` using the
existing `weekdays`, `reminderMinute`, `timeZone`, `startDate`, title, notes and
archive fields. Frequency is derived from weekdays, avoiding contradictory
values. No schema migration or Firestore rules deployment is needed for this
change. Existing rules enforce Personal-only ownership and schedule bounds.

Habit updates now compare the loaded `updatedAt` with the current transaction
snapshot, like course edits. A stale edit/archive fails instead of overwriting
another client's changes. Identical already-committed results are reconciled
as success. Creation retains one document ID across retries. An uncertain
acknowledgement retains and freezes the draft until **Check saved habit** reads
the same ID; it does not create another habit.

Loading, empty, safe error, refresh and retry states are provided. Invalid forms
do not write, pending forms disable duplicate actions, failed saves retain the
draft, and cancelling changes requires confirmation. Archiving requires a
separate confirmation. An account change hides an old form and prevents its
callbacks from applying to the new account. App resume and successful mutations
refresh the list and derived Personal views. Other-device changes require refresh.

## Automated verification

From `TheCode/`:

```sh
flutter analyze
flutter test
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/personal_habits_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

Run Flutter host tests and Android builds sequentially because they share
generated asset directories. Focused tests are in
`test/features/personal/habit_schedule_test.dart` and `habit_widget_test.dart`.
They exercise validation, canonical storage, expected weekday placement, start
dates, timezone/daylight-saving boundaries, dashboard/calendar agreement,
immutable snapshots, retry reconciliation, stale edits, owner replacement,
device reminder reconciliation and narrow light/dark layouts at 3x text scale.

The Android scenario refuses live Firebase configuration. It creates a habit
through the form, reads persisted weekday/time values, verifies matching dates,
recreates the app, switches to Daily, clears reminder time, archives the habit,
and checks stale-edit rejection and account/mode isolation.

### Verified results � 2026-12-04

- `flutter analyze`: no issues.
- `flutter test`: all 495 tests passed, including 15 focused habit tests.
- Android integration: passed on `emulator-5554` with demo Firebase Auth and
  Firestore emulators, using the command above.
- `git diff --check`: passed.

## Manual verification scenario

1. Start a Firebase emulator build, sign in, select Personal and set the profile
   timezone to Africa/Cairo. Open Habits and select Add habit.
2. Attempt to save an empty title. Enter a title, select Selected weekdays and
   clear every day; verify the inline weekday error and no saved record.
3. Select Monday, Wednesday and Friday, a valid start date, and reminder time
   09:15. Save. Verify **3 days each week · Mon, Wed, Fri**, the start date,
   timezone and reminder time. Expand Next scheduled days and verify no other
   weekdays appear. Check the matching daily dashboard and calendar dates.
4. Navigate away/back and restart the app. Verify the same habit and settings
   remain. Edit to Daily and 23:59, save, and verify seven weekday values. Clear
   the reminder time; the habit remains a daily action without a timed calendar
   entry. Test a future start date and a leap-day start date.
5. In a DST-observing zone, preview a selected date with a nonexistent reminder
   time. Verify the habit still appears and the skipped reminder is labelled.
6. Enable Notifications in Preferences. For a future timed occurrence, explicitly
   save a device reminder. Verify scheduled/denied/unsupported feedback. Change
   the habit's time and then remove that weekday; verify the alarm moves and then
   is cancelled. The habit must remain saved if notification permission is denied.
7. Edit a draft and cancel. Verify Keep editing preserves it and Discard changes
   leaves saved values intact. Interrupt connectivity during saving; restore it
   and retry or Check saved habit. Verify one document exists, not duplicates.
8. Edit the same habit from another client. Attempt to save the older draft;
   verify conflict feedback. Close, refresh and reopen to load the saved version.
9. Archive the habit, cancelling the first confirmation and accepting the second.
   Verify it disappears from active lists, dashboard and future reminders after
   restart. Switch to Campus and another account; the original account's habits
   must remain private. Repeat key form actions at large text in dark theme.

This is a manual QA scenario; it is separate from the automated verification.
