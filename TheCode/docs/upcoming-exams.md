# FR-C08 · Upcoming exams and countdowns

Open **Campus → Upcoming exams** or select **Upcoming exams** on a course page.
The signed-in view lists exams across active courses, including those more
than seven days away. Each card shows the course, term, start in the account
time zone, duration and location. Tap a card to open its course. Use the back
action or **Upcoming exams** to return.

The Campus demo uses a fixed sample clock of 09:00 UTC on 11 November 2026.
It makes no Firestore requests. The live countdown requires a signed-in
workspace. Personal mode has no exam page.

## Behavior

- Before start, **Starts in** shows the elapsed time remaining. The countdown
  rounds up to minutes and switches to seconds during the last minute.
- At start the label becomes **In progress** and counts down to the end.
  At the exact end the exam disappears. A long pause resumes from the clock.
- Sort by start instant and then event ID. Exams starting simultaneously
  remain distinct. Daylight-saving changes affect the displayed local time.
  The countdown uses the difference between instants.
- A single timer updates the list at the next visible countdown change.
  Ticks use the same in-memory records and never write countdowns to storage.

## Data and navigation

The existing [exam schema](course-exams.md) links each exam to a course by
`sourceId`. The server query under `users/{uid}/calendarEvents` uses equality
filters for `mode == campus`, `archived == false` and `eventType == exam`.
The separate active Campus course query and exam query both page by document
ID. The display joins courses and excludes ended exams locally. Archived
courses, missing links and ordinary events titled “Exam” cannot appear.

The guarded route is `/campus/exams`. Returning from a linked course,
switching back to Campus, resuming the app, a Campus data change or manual
refresh reloads the data. Reopening the route after launch recalculates
countdowns from saved times. A load failure offers retry and stays distinct
from an empty schedule.

## Manual verification

1. Sign in to a development workspace and create two courses with the same
   code and different terms. Add an exam to the second course for ten days
   from now, then add a one-minute exam to the first course starting in about
   two minutes. Give each a different room.
2. Open **Upcoming exams**. Check the nearer exam appears first and verify
   both rooms, durations, terms and local start times. Tap the later exam
   and check the linked course. Return using **Upcoming exams**.
3. Observe the final seconds, the switch to **In progress**, and removal
   when the minute ends. Repeat while backgrounding the app across a boundary.
4. Switch to Personal. Verify the view and action are absent. Return to
   Campus, refresh and relaunch. Reopen the page and check the remaining exam
   reflects the time elapsed. A second account should see only its own exams.
5. Archive the remaining course. Confirm **No upcoming exams**. Disconnect
   the development backend and refresh, then reconnect and retry. Verify that
   read errors and a successful empty response have different messages.

## Automated verification

Run from `TheCode` with an Android emulator for the integration test.

```sh
flutter analyze
flutter test test/features/campus/upcoming_exams_test.dart test/features/campus/upcoming_exams_widget_test.dart
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/upcoming_exams_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

[Mobile preview](screenshots/upcoming-exams.png) uses fictional exam data.
