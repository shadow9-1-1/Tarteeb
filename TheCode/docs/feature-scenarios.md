# Campus and Personal feature scenarios

The [domain tests](../test/scenarios/feature_domain_test.dart) and
[widget tests](../test/scenarios/feature_widget_test.dart) use the IDs for
UC-03 through UC-05 in the [SRS](../../Documents/Tarteeb_SRS_v1.docx).
The [exam form](course-exams.md) is related Campus coverage under FR-C07.

| Use case | Domain checks | Widget flow |
| --- | --- | --- |
| UC-03 · Manage course and assignment | Empty assignment list, archived course rejection and independent completion totals for two courses sharing a code | Start with no courses, create one, reject an impossible due date and verify the saved assignment on both the course and Campus tasks screens. Edit and complete an assignment while preserving its course ID. |
| UC-03 · Related exam form (FR-C07) | Reject missing courses and impossible dates. Show a leap-day exam on both local dates when it crosses midnight. | Start with no exams. Invalid time, duration and location produce no write. Correct the fields and verify one exam linked to the course. |
| UC-04 · Plan personal day | Empty day, invalid interval, year boundary, adjacent tasks, overlapping tasks and Campus exclusion | Create a task from the empty planner. Reject equal times. Add a conflicting commitment while editing, check the warning names it, then verify **Adjust time** leaves the task unscheduled. Choose **Keep both** and reopen the planner to check the conflict, times and deadline. |
| UC-05 · Track habit | Reject invalid, unscheduled and future dates. Retry a completion concurrently across the New York daylight saving transition. Count only scheduled days and reset after a missed day closes. | Start with no habits. Create a Monday/Friday habit, reject Thursday, log Monday and tap twice on Friday while the save is pending. Reopen to verify today's completion, two unique dates and a streak of two. |

## Run locally

From `TheCode` with Flutter dependencies installed, run the full group or
filter by ID. Replace `UC-03` with `UC-04` or `UC-05` to select another flow.

```sh
flutter test --no-pub test/scenarios
flutter test --no-pub --plain-name UC-03 test/scenarios
flutter test --no-pub --test-randomize-ordering-seed=96 test/scenarios
flutter test --no-pub --test-randomize-ordering-seed=402 test/scenarios
```

Each scenario owns its data. Widget tests fix the app clock at Friday,
4 December 2026, 06:00 UTC. The duplicate-tap test holds the write open
with a `Completer` until both taps have occurred. No wall-clock sleeps,
network calls or devices are required.

Reopening rebuilds navigation and the provider scope over the same in-memory
repositories. This checks that saved data is read back after the screen state
is discarded. The [planner integration test](../integration_test/personal_planner_test.dart)
covers storage with Firebase emulators.

## Manual verification

Use a fresh test account. For a device persistence check, restart the app
after saving each flow and verify the same records appear in the correct mode.

1. In Campus, create a course and a dated assignment. Find it in both course
   details and Campus tasks. Rename it, complete it and verify the course total.
   Try an exam with zero minutes, then save a 90-minute exam at 23:30 with
   a location. Verify one exam belongs to the course.
2. In Personal, schedule a call for 09:30–10:30. Try scheduling a second task
   for 09:00–09:00, then 09:00–10:00. Check the validation error, then the
   warning naming the call. Try **Adjust time**, then **Keep both** and
   check both times remain visible.
3. Create a habit scheduled for today and one other day of the week, starting last
   week. Log the previous scheduled day, then tap **Mark complete** twice
   quickly for today. Verify today's completion and a two-day streak. Selecting
   a rest day must leave the streak unchanged.
