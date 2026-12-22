# FR-C04 · Weekly academic timetable

Open **Campus → Weekly timetable**, or use **Weekly timetable** in a course.
The offline workspace opens the same view from **Class schedule** with its
fixed sample week of 9–15 November 2026. Personal mode has no timetable route.

The timetable shows Monday through Sunday in the account time zone. Each day
lists classes by start time, including classes earlier in the week. The course
color, code, title, term, meeting type, available room and custom meeting title
help distinguish entries. Tap a class to open its course. Use **Weekly timetable**
there or the system back action to return to the selected week.

- Use the arrows to move one week, the calendar button to choose a date, or
  **This week** to follow the current date again.
- `/campus/classes` follows the account clock. An explicit selection uses a
  link such as `/campus/classes?week=2026-12-07`. The date is normalized to
  Monday. An invalid date falls back to the current week. Switching modes,
  refreshing the timetable or reopening this link preserves the selected week.
  A fresh launch still follows the account's existing startup preferences.
- Empty days and weeks have separate labels. A failed read offers a retry
  without reporting an empty schedule.

## Data and time rules

The signed-in view fetches the owner's profile plus active Campus courses,
meetings, calendar events and tasks under `users/{uid}`. It uses the existing paged
Firestore queries for `mode == campus` and `archived == false`. It joins
meetings to courses by `courseId` and linked calendar blocks to meetings by
`sourceId`. Orphaned links, archived sources, unrelated blocks, assignments
and Personal records cannot appear as classes.

The [schedule conflict summary](schedule-conflicts.md) checks active classes
and timed activities for the selected week, including weeks without classes.

The [calendar calculator](calendar.md) expands [weekly meetings](course-meetings.md)
in the saved time zone within the inclusive start and end dates. A matching
explicit block replaces the generated occurrence. Ties retain distinct IDs.
Classes that cross midnight in the account zone appear on both dates with
the portion on each date shown. An end at midnight is shown as 24:00 and
does not create an extra class the next day. Nonexistent daylight-saving
times are skipped.

Changing weeks reuses the loaded records. Returning from a course, switching
back to Campus, resuming the app, pressing refresh or acknowledging a Campus
change reloads the records. The timetable writes no copies of occurrences.

## Manual verification

1. In a Firebase development workspace, create two courses. Give them the
   same code and different titles to check that links use the correct ID.
2. In **Weekly meetings**, add a Monday lab from 14:00 to 15:00 to one course,
   then a Monday lecture from 09:00 to 10:00 to the other. Add a Wednesday
   tutorial. Give all three a date range from this Monday through next Sunday.
3. Open **Weekly timetable**. Check that the lecture precedes the lab under
   Monday, the tutorial appears under Wednesday, and free days say **No classes**.
   Compare the rooms, types and time zone with the saved records.
4. Go forward one week. Tap the lab, confirm the course title and edit its room.
   Return with **Weekly timetable**. Check that the new room appears and
   the week stays selected. Switch to Personal and back, then refresh.
5. Advance beyond the end date and confirm **No classes this week**. Use the
   date picker to return to a date inside the term. Relaunch, reopen the
   timetable and check that the edited room persists. Archive a meeting
   and confirm that its occurrences disappear.
6. Sign in as another user and verify that the first user's classes are absent.

## Automated verification

Run from `TheCode` with a development Android emulator for the integration test.

```sh
flutter analyze
flutter test test/features/campus/timetable_test.dart test/features/campus/timetable_widget_test.dart test/app/campus_test.dart
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/timetable_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

Offline widget renders use fictional classes in the [mobile view](screenshots/timetable-mobile.png)
and [wide dark view](screenshots/timetable-wide-dark.png).
