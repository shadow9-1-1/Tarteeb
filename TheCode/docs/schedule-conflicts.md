# FR-C12 · Campus schedule conflicts

Open **Campus → Weekly timetable** to see overlaps for the selected week.
The summary shows the shared interval in the account time zone and both
activity names. **Show more conflicts** reveals additional pairs. The class
list remains grouped by day and time. An activity-only week can have conflicts
even when there are no classes.

[Weekly summary](screenshots/timetable-conflicts.png) ·
[Warning before saving](screenshots/schedule-warning.png)

## What happens when saving

Creating or editing a weekly meeting, adding an exam or study session,
or scheduling a timed Campus task checks the signed-in user's latest schedule.
**Adjust time** returns to the draft without writing. **Keep both** saves the
proposed record and preserves existing activities. A recurring proposal shows
the first overlap with each conflicting source across its inclusive term.
The [shared overlap review](overlap-warnings.md) also covers a reopened task
and a study slot that became occupied during review. It checks the latest
conflicts again after consent. Checking skips the old version of an edited record and does not run when
archiving a meeting. A failed read keeps the draft for retry.

The check is advisory. Another device can change the schedule between the check
and the write. Refresh the timetable to see conflicts from the latest saved
records. A read error offers retry and does not report a clear week.

## Calculation

- Read the current profile and page through active Campus courses, meetings,
  calendar events and tasks under `users/{uid}`. The existing owner and mode
  checks apply. Conflict results are derived locally, with no new collection,
  permission, index or counter. Browsing weeks reuses the loaded records.
- Resolve sources by kind and stable ID. Ignore archived and missing sources,
  completed tasks, untimed deadlines and Personal records. A task with a
  scheduled start and end still occupies time if it has a separate deadline.
  A linked calendar block replaces the same generated occurrence at the
  same instant. Distinct courses can share a code.
- Expand weekly classes using the same time-zone and daylight-saving rules as
  the calendar. Skip nonexistent local times. Compare actual instants using
  inclusive starts and exclusive ends. An activity ending exactly at the next
  start is conflict-free. An overlap lasts from the later start to the earlier
  end. Each pair is listed once per week even across midnight.

## Manual verification

1. In a development account, open an active course. Save a weekly Monday
   lecture from 09:00 to 10:00 for at least three weeks. In a different
   course add a Monday lab from 10:00 to 11:00. Verify no warning.
2. Edit the lab to start at 09:45. Check both names and 09:45–10:00.
   Choose **Adjust time** and confirm the draft is preserved. Cancel and
   reopen the lab to check the old time. Repeat and choose **Keep both**.
3. Open the weekly timetable, refresh and relaunch. Check the same warning
   in each shared week, then navigate outside the term. Restore the lab's
   original start and confirm the warning clears.
4. Schedule a study session for 09:30 on the last Monday of the term.
   Keep the overlap and verify it appears only in that week. Try a matching
   exam and a timed Campus task. Verify an ordinary due date alone creates
   no conflict. Switch to Personal and then another account and confirm
   neither shows the first account's Campus conflicts.
5. Disconnect the development backend and refresh. Confirm an error is
   displayed. Reconnect and retry without losing the selected week.

## Automated verification

Run from `TheCode` using the local Android emulator ID.

```sh
flutter analyze
flutter test test/features/campus test/features/shared/calendar test/app/task_validation_test.dart
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/timetable_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
