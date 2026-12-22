# FR-C11 · Course progress

Open **Campus → Courses** and select a course. The **Course progress** card
shows all-time study time, saved focus sessions, completed assignments,
completion percentage and remaining assignments. It also works for a course
with no scheduled study sessions. Archived courses retain their linked history.

[Mobile preview with fictional data](screenshots/course-progress.png)

## How the totals work

- Study time sums active seconds from saved, non-archived Campus focus
  sessions. A session belongs to the course by its direct `courseId` or by
  its `taskId` matching an active assignment in that course. Assignment-linked
  time follows the assignment's current course and drops out if it is archived.
- A [scheduled study session](study-sessions.md) can have several recorded
  runs. Each receipt contributes once, regardless of whether it also appears
  on a study plan. Planned durations, calendar events, unlinked timers and
  pauses add no time. Sum seconds before converting to whole minutes and
  displaying any remaining seconds.
- Completion divides the number of linked, non-archived Campus assignments
  with status `completed` by the total number of such assignments across all
  statuses. This includes undated assignments and completed records that
  predate completion timestamps. Reopening an assignment lowers the count.
  The card displays a whole percentage and distinguishes tiny nonzero or
  nearly complete fractions from 0% and 100%. An empty course has no rate.
- The existing course detail read uses the signed-in owner's Campus data.
  It queries active `focusSessions` by course ID and in batches of up to ten
  assignment IDs using `taskId`. Each query reads all pages. Course codes and
  titles never determine attribution. The records layer rejects mixed owners
  and duplicate document IDs. No aggregate document, counter write or schema
  change is required.
- The assignment query has an index in `firestore.indexes.json` on
  `focusSessions(mode, archived, taskId)`. Include it in the Firestore index
  rollout and verify it is ready before production use.
- Confirmed Campus changes, returning from an assignment, app resume and
  **Refresh** reload the course. A failed read shows retry instead of partial
  metrics. Personal mode has no course progress card.

## Manual verification

1. In a development account, create two Campus courses with the same code
   and different terms. Open the first. Check zero minutes, no recorded focus
   sessions and no completion percentage.
2. Add two assignments. Complete one, return to the course and verify **1 of 2
   completed · 50%** and **1 remaining**. Reopen it and verify 0%. Complete
   both and verify 100%. Refresh and check that the result persists.
3. Schedule a 20-minute study session. Check that the study total stays at
   zero until a run finishes. Open the linked timer, run for over a minute,
   pause, resume and finish early. Compare the course total with the actual
   time in focus history. Repeat and check that each run contributes once.
4. Relaunch, reopen the course and verify both totals. Switch to the other
   term, Personal and a second account. Confirm the first course's progress
   does not appear. In the original account disconnect the development
   backend, refresh, reconnect and retry. Verify the saved totals return.

## Automated verification

Run from `TheCode`. Replace the Android device ID as needed. The shared
FR-C09 and FR-C11 integration test seeds a 55-second assignment run, records
65 seconds on a planned session, then verifies two minutes and an assignment
status change after a fresh app mount.

```sh
flutter analyze
flutter test test/features/campus/course_metrics_test.dart test/features/campus/course_detail_test.dart test/features/campus/course_detail_widget_test.dart
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/study_sessions_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
