# FR-P17 — Suggested Personal task order

Open **Suggested order** on the Personal dashboard or in **Personal tasks**.
The dashboard previews the first suggestion. The full view shows numbered
tasks with their local deadline, priority and estimated effort. Open a row
to review the task. Use **Edit task** to change its inputs. **Refresh order**
reloads saved tasks. Viewing suggestions never updates deadlines, status,
time blocks, calendar events or the ordinary task list order.

## Ranking rules

The SRS specifies three inputs and leaves precedence open. Both views and
[Campus Task order](pending-task-order.md) call `TaskOrder.suggest` with the
same rules.

1. Use active Personal tasks belonging to the current user. Include To do
   and In progress. Resolve each repeating task to its current occurrence
   (or its first date before the series starts), then skip completed tasks.
2. Group by urgency in this order — overdue, due today, due later, undated.
   A date-only deadline is overdue on the following local day. An exact
   deadline becomes overdue after its instant. Use the profile time zone
   for the calendar date, with UTC for an unconfigured demo.
3. Within a group put High before Normal before Low. Within one priority
   use the earliest deadline first. Untimed deadlines follow timed ones
   on the same day. Compare instants across repeated daylight saving hours.
4. For equal deadlines prefer shorter estimates (1–1440 minutes). Missing
   estimates follow known values. Scheduled block lengths do not supply
   estimates. Finally sort by stable task ID so reloads and different
   repository return orders produce the same result.

The clock refreshes each minute and on resume. Suggestions derive from the
existing account-scoped task records. No additional stored ranks, schema
changes or Firestore rules are needed.

## Manual verification

1. In an empty Personal workspace, open Suggested order and choose New task.
   Create **Buy stamps** due today, High priority, 15 minutes. Create
   **Call** due today, High, 5 minutes and **Read** due yesterday, Low,
   45 minutes. Add **Plan** with no due date or effort.
2. Check that the dashboard suggests Read. Open Suggested order. Expect
   Read, Call, Buy stamps, Plan. Expand **How tasks are ranked** and check
   the priority, due and effort labels. Check that existing blocks are unchanged.
3. Open Read and mark it completed. Return to suggestions. Call should be
   first. Edit Call, try 0 minutes and confirm the validation error. Save
   30 minutes instead. Reopen Suggested order and check that Buy stamps
   now precedes Call. Change Call to Low and 1 minute. Buy stamps stays first.
4. Reload while signed in and check the same order. Switch to Campus and
   confirm Task order shows only Campus tasks. Sign in as a different user
   and verify none of the first user's tasks appear.
5. Across profile midnight, resume the app and verify unfinished tasks from
   yesterday show as overdue. A daily task completed yesterday should now
   have one open occurrence for today.

## Automated verification

Run from `TheCode`. The Android test requires local emulators only.

```sh
flutter test test/features/personal/task_order_test.dart test/features/personal/suggested_order_widget_test.dart
firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/personal_task_order_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
