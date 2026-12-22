# FR-C09 · Scheduled study sessions

Open **Campus → Courses**, select an active course, then choose **Schedule study
session**. Enter a date, start time and whole minutes. The form uses the account
time zone and rejects impossible dates and times, including skipped local times.
The existing focus timer supports 1–180 minutes, so a plan uses that same range.
Saving a plan does not start the timer or change timer preferences.

The course lists plans by start time with the saved ID as a tie-breaker.
**Open focus timer** opens `/campus/focus?study=<planId>`. The timer resolves
the plan and course for the signed-in owner and checks them again at Start.
A running, paused or unsaved timer takes precedence. Finishing a run adds its
active time to that plan. Starting another run for the same plan creates a new
receipt. A retry of the same run reuses its original ID.

[Scheduling form](screenshots/study-session.png) · [Linked timer](screenshots/study-focus.png)

## Storage and rollout

- The plan is a Campus `calendarEvents` document with `eventType: studySession`,
  `sourceType: course`, the stable course ID in `sourceId`, UTC `startsAt` and
  `endsAt`, an IANA time zone and `durationMinutes`. It appears in the Campus
  calendar and stays separate from exams. Each user's collections live under
  `users/{uid}`.
- The device stores the timer and link until completion. Each completed
  `focusSessions` receipt carries `courseId` and `studySessionId`. The course
  query filters active Campus records by course ID. The plan total sums
  `durationSeconds` for matching receipts and converts to minutes and seconds
  after summing. Pauses and planned minutes contribute no active time.
  See [focus record behavior](focus-session-records.md) for sub-second finishes
  and recovery after an interrupted save.
  [Course progress](course-progress.md) combines saved runs across plans,
  direct course focus and active assignment links.
- Existing events and receipts require no backfill. Release compatible readers
  and the updated Firestore rules before enabling writes. Older strict readers
  can reject the added fields.

## Manual verification

1. Sign in to a development account with two courses sharing a code in
   different terms. Open the second course. Cancel the form once and confirm
   nothing was saved. Try an invalid date and durations of 0, 1.5 and 181.
   Verify inline errors and retained input.
2. Save a 35-minute session for tomorrow at 09:15. Check the time zone, the
   planned duration and zero focused time. Reopen the course after relaunch.
   Confirm the session appears in the Campus calendar and only on the selected
   course. Check that **Upcoming exams** excludes it.
3. Open the timer from the plan. Check the course, term and 35:00. Start,
   pause after at least ten seconds, leave the app and reopen it. Resume and
   finish early. Verify one saved run, the correct **Open linked course**
   destination and a total excluding the pause. Check that timer preferences
   are unchanged. Repeat the run and confirm the total increases once.
4. Switch to Personal and then sign in as a different user. Check that
   neither shows this course's plan or linked history. With the original
   account, archive the course and reopen the saved timer URL. Confirm the
   session is unavailable. Restore connectivity after a failed load and retry.

## Automated verification

Run from `TheCode` with the development Android emulator ID substituted below.

```sh
flutter analyze
flutter test test/features/campus/study_session_test.dart test/features/campus/study_session_widget_test.dart
npm --prefix test/firestore_rules test
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/study_sessions_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
