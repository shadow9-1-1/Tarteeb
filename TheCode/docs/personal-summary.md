# FR-P14 — Personal performance summaries

Open **View summary** on the Personal dashboard or choose **Summary** in
the app bar. The dashboard covers the last seven profile dates including
today. The report accepts any inclusive **From date** and **Through date**
in YYYY-MM-DD format. Choose **Show summary** to apply them. The applied
dates are part of the route, so a reload or a trip to task details and
back retains them. An invalid draft leaves the last applied results intact.

## How totals are calculated

- **Completed tasks** counts active one-time tasks by the local date of
  their saved completion timestamp. A reopened task stops counting.
  Undated legacy completions are disclosed separately. Each date in a
  repeating task's saved completion set counts once. Its latest timestamp
  never adds an extra completion.
- **Recorded focus time** sums active seconds from saved Personal sessions
  by the profile date on which each session ended. Pauses, planned minutes
  and unsaved timers contribute nothing.
- **Habit performance** counts distinct completed dates that match each
  active habit's current weekday schedule. The same range labels apply in
  each habit's time zone. Counting starts at the later of the selected
  start and the habit start, and stops at the earlier of the selected end
  and today in that zone. Undo removes the check. The total percentage
  divides all check-ins by all scheduled habit days and rounds for display.
  A habit scheduled five times and one scheduled twice contribute seven
  opportunities. No scheduled days gives an empty state.

The dashboard reuses its planning snapshot and the habit controls' private
completion reads. A failed history read has a retry action and cannot
produce a partial percentage. Refresh or resume to reload external changes.
Campus retains its task and focus report. The demo uses its existing
session data. No new database fields, rules or indexes are required.

## Manual verification scenario

1. Sign in as A. In Personal, complete one one-time task today, save a
   focus session, and create a daily habit beginning yesterday in the
   profile time zone. Check off yesterday only.
2. Open **View summary**. Verify the task title, saved focus duration and
   session count, and **1 of 2 check-ins** with 50% for the habit.
3. Set both dates to today. Verify 0% for the habit. Try an invalid range
   and confirm the applied report stays unchanged. Open the completed task,
   return and reload the selected range.
4. Check off today's habit. Return to the report and select **Refresh
   summary**. Verify 100%. Undo it and confirm the rate returns to 0%.
5. Choose dates before the habit began. Verify the empty schedule message.
   Switch to Campus and confirm the habit section is absent. Sign in as B
   and verify that A's tasks, sessions and habits are private.

## Automated verification

From `TheCode/` with a local Android emulator for the integration scenario.

```sh
flutter test test/features/personal/personal_summary_test.dart test/features/personal/personal_summary_widget_test.dart test/app/summary_test.dart test/features/shared/summary
firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/personal_summary_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
