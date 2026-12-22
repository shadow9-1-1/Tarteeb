# FR-P05 — Personal schedule conflicts

Personal checks a new time block, a changed task schedule or a reopened timed
task in the editor before saving. **Schedule conflict** lists both titles and
the time they share in the profile time zone. **Adjust time** and Back leave
the draft open without writing. **Keep both** saves the proposed change and
leaves the other records untouched. [FR-I01](overlap-warnings.md) checks
again after confirmation, including when reopening a timed task. Multiple
conflicts offer **Keep all**.

The Personal dashboard shows today’s conflicts. The planner groups them by
day and Calendar shows them for the selected day, week or month. **Show more
conflicts** reveals additional pairs when more than three overlap. A conflict
disappears once the intervals no longer overlap. A kept conflict stays visible.

## Rules

- Only active Personal time blocks, eligible linked calendar events and
  incomplete Personal tasks with both endpoints take up time. A separate task
  deadline never hides a scheduled interval from conflict detection.
- A date-only or timed deadline, a reminder or a holiday has no duration.
  Archived records, missing or inactive sources and Campus records are ignored.
  An explicit linked event replaces the generated occurrence with the same
  source and start instant. A draft skips its own saved record.
- For each pair, the shared time starts at the later start and ends at the
  earlier end. Equal endpoints are adjacent. Identical, nested and partially
  overlapping intervals conflict. Three simultaneous intervals yield three
  distinct pairs.
- Comparisons use exact instants. Local calendar boundaries account for
  daylight saving and overnight intervals. A conflict ending at midnight
  belongs only to the previous date. The calendar lists a pair once per
  selected period. The planner shows it on each occupied day.
- The app computes conflicts from the signed-in user’s records. It never
  stores a conflict flag, moves an event or deletes a record to resolve an
  overlap. Refresh after an external change. The save check reads fresh
  records and guards against account changes. It does not lock other devices
  between confirmation and commit. A failed read offers **Retry check** or
  **Keep editing**. The demo uses the current UTC session.

## Manual verification scenario

1. Sign in as A and open **Personal → Open planner**. Add **Read** for today
   from 09:00 to 10:00. Add **Walk** for 09:30 to 10:30. Confirm that the
   warning shows both titles, today’s date, 09:30–10:00 and the profile zone.
2. Choose **Adjust time**. Verify the title and inputs remain. Change Walk to
   10:00–10:30 and save. No conflict should appear.
3. Schedule a Personal task from 09:45 to 10:15, with a deadline next week.
   Verify the two conflicts, then choose **Keep both**. Check that Read and
   Walk retain their original times. Confirm both warnings on the dashboard,
   in the planner and in Calendar Day, Week and Month. Check the next day.
4. Reopen the signed-in app and revisit the date. Reschedule the task to
   10:30–11:00. The warnings should clear and its deadline should remain.
5. Try two overnight blocks whose shared time ends at midnight. Check the next
   day for a false warning. Repeat with an overlap extending past midnight.
6. Switch to Campus and then to account B. Verify A’s conflicts are absent.
   On A’s account, interrupt connectivity during a check and verify the draft
   survives. Restore connectivity and retry.

## Automated checks

From `TheCode/`, run the focused tests and the Android emulator scenario.

```sh
flutter test test/features/personal/personal_schedule_test.dart test/features/personal/personal_schedule_widget_test.dart
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/personal_time_block_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
