# FR-C03 · Weekly course meetings

Open **Campus → Courses → an active course → Weekly meetings** in a signed-in
Firebase workspace. The offline sample stays read-only.

Each series repeats on one weekday between two inclusive dates. Add a second
meeting for another weekday or time. The course lists all saved, unarchived
series in weekday, start time and ID order, even outside the seven-day upcoming
events window. Editing or archiving affects the entire series. Archiving keeps
the record and its course link. Open [Weekly timetable](timetable.md) to see
classes across all active courses for a selected week.

- Choose Lecture, Lab or Tutorial and Monday through Sunday. Times use the
  24-hour clock. End must follow start on the same day. Type `24:00` for an
  end at midnight. The date range must include the selected weekday.
- Room and title are optional. A new meeting starts with the course room if
  available. A blank title uses the course code and type for calendar entries.
- New meetings use the account time zone. Edits keep the original zone.
  The existing [calendar](calendar.md) and upcoming events convert occurrences
  to the viewer's zone and skip nonexistent local times at daylight-saving gaps.

## Storage and refresh

The course view reads `users/{uid}/meetings` with equality filters on `mode`
(`campus`), `archived` (false) and `courseId`, paged by document ID. The existing
v1 meeting schema stores weekday 1–7, local minute offsets, kind, room, title,
time zone and date bounds. The owner transaction checks the linked course and
rejects stale edits. Firestore rules require an active same-owner Campus course
and keep the course ID fixed on update.

Acknowledged writes refresh Campus data and notify the reminder lifecycle.
A rejected write keeps the draft. For an unconfirmed result, **Check saved
meeting** reads the same ID before retrying. If the server version changed,
close the form and refresh the course.

## Manual verification

1. With the Auth and Firestore emulators running, sign in and create two courses
   with the same code in different terms. Open the first course.
2. Choose **Add meeting**, Lab and Monday. Enter 09:15 for both times and
   select dates from today through four weeks from today. Save and verify
   the time error. Try 09:00 as the end and verify that it is still rejected.
3. Set the end to 10:30 and room to B12. Try a date range containing only a
   Tuesday, verify the weekday error, then restore the four-week range and save.
4. Reopen the course after restarting the app. Verify Monday, 09:15–10:30,
   Lab, B12, both dates and zone. Check two consecutive Mondays in the Campus
   calendar and a Monday beyond the end date. Only the first two should show it.
5. Edit to Tutorial, Tuesday and C01. Confirm the previous slot disappears and
   the meeting ID stays the same in the emulator. Check the other course,
   Personal mode and a second account for isolation.
6. Add a separate lecture. Cancel archiving the tutorial, then confirm archive.
   Refresh and verify only the lecture remains active and the tutorial record
   still has its original course ID and `archived: true`.

## Automated checks

The Android integration test passed against local Auth and Firestore emulators
on API 37. It created a Sunday lab, reloaded the course with fresh providers,
changed the lab to a tutorial, rejected a stale write and confirmed that archive
preserved the stored ID and left a second course unchanged.

To repeat the checks, run these commands from `TheCode`. The last command
assumes an Android emulator named `emulator-5554`.

```sh
flutter analyze
flutter test test/features/campus/meeting_form_test.dart test/features/campus/meeting_widget_test.dart
npm --prefix test/firestore_rules test
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/course_meetings_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

Offline Flutter widget renders with fictional data show the
[editor](screenshots/course-meeting-editor.png) and
[saved schedule](screenshots/course-meetings.png).
