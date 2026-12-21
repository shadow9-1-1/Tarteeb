# FR-C07 · Create a course exam

In a signed-in workspace, open **Campus → Courses**, choose an active course
and select **Add exam** under **Exams**. The form shows the course code,
title, term and account time zone. To use a different course, cancel and open
that course. The offline sample remains read-only.

- Pick or enter the date (`YYYY-MM-DD`) and start time (`HH:mm`, 24-hour).
  Invalid dates and times skipped by a daylight-saving change are rejected.
- Enter a positive whole number of minutes and a nonblank location of up
  to 160 characters. Duration is elapsed time, including across midnight
  or a clock change. The end instant must fit the Firestore timestamp range.
- **Save exam** adds the exam to the course and Campus calendar. The course
  shows saved exams in start-time order even outside the seven-day upcoming
  window. Times display in the current account zone. Open
  [Upcoming exams](upcoming-exams.md) to see countdowns across courses.
- A failed write keeps the draft. If confirmation is lost, **Check saved exam**
  reads the same event ID before allowing a retry. A changed account hides
  the draft. A missing or archived course cannot accept an exam.

## Storage and rollout

Each exam is one [calendar event](schema/firestore-schema.md#calendar-event)
under `users/{uid}/calendarEvents/{eventId}`. The course view reuses the
existing owner-scoped, paged Firestore query for active Campus events and
filters by `sourceType == course`, `sourceId == courseId` and `eventType == exam`.
The transaction and rules check the course belongs to the signed-in account
and is still active. [Campus reminders](campus-reminders.md) use the same
event ID. No new collection or index is needed.

Existing calendar records need no migration. Older strict readers reject the
new fields. Roll out compatible readers and the updated Firestore rules
before allowing exam writes in a shared environment.

## Manual verification

1. In a Firebase development workspace, create two courses with the same code
   in different terms. Open one and confirm **Add exam** shows its term.
2. Enter an impossible date, `24:00`, zero minutes and a blank location. Save.
   Confirm the errors and that no exam appears. Also try negative and fractional
   minutes. Correct the date and time, cancel and confirm no record was added.
3. Enter a date more than a week away, `09:15`, `90` and `Hall B`. Save once.
   Confirm one exam on that course and a Campus calendar entry ending at 10:45.
   Check the other course, Personal calendar and a second account for isolation.
4. Reopen the first account and course after restarting. Verify the same date,
   time, duration and location. Check the stored event ID and course ID.
5. Open the form again, archive the course from another client, then try to
   save. Confirm the save fails and refreshing the course hides **Add exam**.

## Automated checks

Run from `TheCode`. The last command needs a running Android emulator.

```sh
flutter analyze
flutter test test/features/campus/exam_test.dart test/features/campus/exam_widget_test.dart
npm --prefix test/firestore_rules test
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/course_exams_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

[Exam form preview](screenshots/course-exam.png) uses fictional data.
