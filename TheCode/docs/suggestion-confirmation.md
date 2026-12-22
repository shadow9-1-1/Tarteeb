# FR-I04 — Review schedule suggestions

## Preview a task

Open **Calendar → Find free time** in Campus or Personal. Check your hours
and choose **Preview tasks** beside a free interval. If several tasks fit,
select one from **Pending task**. The options are alternatives for the same
time. The preview shows the title, current schedule or Unscheduled, proposed
start and end, time zone and UTC offsets.

- **Cancel**, Back and tapping outside the preview leave the calendar intact.
  Choosing another task only changes the preview.
- **Confirm schedule** sets the time on one unscheduled task.
  **Confirm move** replaces the selected task's schedule with the displayed
  interval. No other task, class, time block, deadline or estimate is edited.
- For Campus **Find study time → Review slot**, the editable form shows
  the proposed new session with both endpoints. Edits update the preview.
  **Save study session** creates one new event. An occupied slot still needs
  a separate [overlap decision](overlap-warnings.md).

## Calculation and safeguards

`TaskSuggestion.forGap` takes a calendar snapshot, mode, selected gap and
clock instant. It offers [pending tasks in rank order](pending-task-order.md)
that fit completely in the gap, starting at the first whole minute in the
gap strictly after the reference instant. Exact fits are allowed. Moves use
the existing elapsed duration. New schedules use estimated minutes or a
visible 25-minute default. Tasks with active separate linked blocks and
assignments without an active course are excluded. For repeat series the
scheduled interval is a single block. The repeat rule stays unchanged.

The preview remains fixed during review. On confirmation, the app checks
the current account, task, time zone, active occurrence, future start and
availability again. An expired or occupied proposal requires a new preview.
The task write checks the saved task again inside the Firestore transaction
and patches only its start, end and audit timestamp. This prevents a stale
client from overwriting a concurrent task edit. A new, unrelated booking
could still appear between the availability read and the task write.
The demo applies the same check to session data. No schema change is needed.

While a save is pending, controls are locked. After an uncertain write,
**Check saved time** only reads the original task to verify its endpoints.
A failed check never retries the write automatically. Successful changes
refresh the mode's records and reminders. Calendar entries retain the
[existing deadline display rules](calendar.md). Recheck free time or open
the task to verify the saved interval.

## Manual verification

1. Tomorrow, schedule **Read** from 14:00–14:30 with an estimate of 15
   minutes and a deadline next week. Create an unscheduled **Walk** with
   a 20-minute estimate. Leave 09:00–10:00 free.
2. Find free time from 09:00–10:00. Preview Read and verify the old time
   and the proposed 09:00–09:30. Switch to Walk and verify Unscheduled
   and 09:00–09:20. Cancel. Check both tasks retain their original times.
3. While previewing Read, book 09:00–09:15 on another device using the
   same account and mode. Confirm the original move. Expect a stale preview
   message and no task change. Close it and review the updated gap.
4. Confirm Read for 09:15–09:45. Reload and check its saved times, estimate
   and deadline. The other booking and Walk should be untouched. Repeat with
   an unscheduled task and verify that only the selected task is scheduled.
5. In Campus review a suggested study slot, edit the duration and verify
   the displayed end changes. Cancel and check no event was created.
   Reopen it, save and verify exactly one new session.

## Automated checks

Run from `TheCode` with a local Android emulator for the integration scenario.

```sh
flutter test test/features/shared/calendar/task_suggestion_test.dart test/features/shared/calendar/task_suggestion_widget_test.dart test/features/campus/study_slots_widget_test.dart
firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/calendar_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
