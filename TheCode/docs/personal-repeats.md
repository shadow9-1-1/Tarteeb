# FR-P12 — Daily and weekly repeats

In **Personal → Personal tasks**, create or edit a task, select **Daily**
or **Weekly** and enter a first due date. Weekly repeats on the same weekday.
The deadline repeats. A separate time block keeps its original start and end.
Choose **Does not repeat** to keep only the current task.

The task list shows one row per series, using the most recent scheduled date
or the first date for a future series. The Personal day view shows today's
work. The calendar shows open deadlines for the selected period and upcoming
activity covers seven profile days. Completing one date leaves future dates
open. The next date starts with unchecked steps. Reopening removes only that
date from the completion set. Changing the first date or frequency starts a
new schedule.

In **Personal → Habits**, choose **Daily**, **Weekly** for one weekday or
**Selected weekdays** for several days. Weekly starts on the chosen weekday
on or after the start date. The habit’s own time zone determines its dates.
The dashboard includes habits without reminders. Timed reminders also appear
in the calendar and upcoming view. A missing spring clock time skips that
reminder and keeps the day's action. A repeated fall clock time produces one
reminder.

## Storage

One owner-scoped task holds its rule and completed dates. A habit uses its
existing weekdays and date-keyed completion logs. Rendering a page never
writes or copies a task or habit. Each occurrence uses its source ID and
calendar date. The demo stores changes for the session and uses UTC for task
dates. Existing records need no migration. Deploy the updated Firestore
rules before using repeating tasks in a live environment.

## Manual verification scenario

1. Create a Personal task and select **Daily**. Try saving with a title
   and no date. Check for a date error. Choose today and save.
2. Reopen the app. Check the task list for one row. Open the calendar week
   twice and verify one deadline per day beginning today.
3. Complete today's task. Check that tomorrow stays open. Reopen today,
   then complete it again. Verify there is still one deadline per open date.
4. Create a weekly task due Friday. Create a weekly habit for Friday with
   a reminder. Navigate between month and week. Check for one occurrence
   per source on each Friday from its start.
5. Reload after profile midnight. Verify the daily task is open again. Change
   the habit to Daily and verify the seven scheduled dates. Turn off task
   repeats and verify that future generated deadlines disappear.
6. Switch to Campus and check that task repeat controls are absent. Sign in
   as a second user and verify the first user's records are private.

## Automated verification

Run from `TheCode/` with a local Android emulator for the integration test.

```sh
flutter test test/features/personal/personal_repeat_test.dart test/features/personal/personal_repeat_widget_test.dart
npm --prefix test/firestore_rules test
firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/personal_repeats_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
