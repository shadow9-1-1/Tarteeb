# FR-P04 — Personal calendar time blocks

In **Personal**, choose **Open planner** or **Calendar**, then **Add time block**.
The form starts on the selected date with 09:00 to 10:00 as editable defaults.
Enter a title and choose **Save time block**. The current view moves to the
start date after a confirmed save. A standalone block does not create a task
or change a deadline, checklist or habit.

The trimmed title must contain 1–160 characters. Both dates (`YYYY-MM-DD`)
and 24-hour times (`HH:mm`) are required. The end must be later than the
start. Dates and times use the displayed profile time zone and the
[planner’s validation rules](personal-planner.md), including daylight-saving
gaps and repeated times. Overnight blocks appear on every date they occupy.
An end at midnight excludes the following date. Overlapping blocks are
allowed after [reviewing the conflict warning](personal-conflicts.md).

The planner orders scheduled tasks and standalone blocks together and counts
each block once per period. Calendar shows the same events in Day, Week and
Month. The signed-in dashboard lists today’s blocks under **Today’s events**
with their local times and upcoming, ongoing or ended status.

Firebase builds save an unlinked Personal `CalendarDocument` with UTC endpoints
under `users/{uid}/calendarEvents/{id}`. The existing owner-bound transaction,
rules and event schema apply. Retrying a draft reuses its ID and checks any
uncertain save against the stored fields. Successful saves refresh Personal
planning data. Use Refresh for changes from another device. The demo uses
UTC and keeps blocks for the current session only.

## Manual verification scenario

1. Sign in to the emulator build as A, select Personal and set the profile
   time zone to Africa/Cairo. Open Calendar, select Day and choose Today.
2. Choose **Add time block**. Enter spaces for the title and identical start
   and end times. Save and verify both field errors and no new event.
3. Enter **Read** with today’s date and 13:00 to 15:00. Save and verify a
   single entry with those times. Open the dashboard and check its status.
   Open the planner and confirm the same block is present without a new task.
4. From the planner, add **Night walk** starting today at 23:30 and ending
   tomorrow at 00:00. Check both days in Week and Calendar. It should appear
   only today. Repeat with an end of 00:15 and a distinct title. Choose **Keep both**. This block
   should appear on both days and count once in the week containing its start.
5. Change a draft and cancel. Check **Keep editing** and **Discard changes**.
   Interrupt connectivity on another save, check that inputs survive a failed
   save, restore connectivity and retry. Verify only one copy is present.
6. Relaunch as A and revisit the dates in Month and Day. Check Campus and then
   sign in as B. Neither should show A’s Personal blocks. Campus should have
   no **Add time block** action.

## Automated checks

Run from `TheCode/` with the Android emulator available for the last command.

```sh
flutter analyze
flutter test test/features/personal/personal_time_block_test.dart test/features/personal/personal_time_block_widget_test.dart
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/personal_time_block_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
