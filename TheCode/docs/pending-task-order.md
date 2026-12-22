# FR-I03 — Deterministic pending task order

Open **Campus tasks → Task order** or **Personal tasks → Suggested order**.
The Personal dashboard also previews the first suggestion. Each row shows
its rank, local deadline, priority and estimated effort. Select a row to
review or edit the task. **How tasks are ranked** explains the rules.
**All tasks** returns to that mode's ordinary list.

## Rules

`TaskOrder.suggest` ranks one account's active tasks in one mode. It takes
the task snapshot, mode, reference instant and profile time zone as explicit
inputs. It returns an immutable list without changing the input, saving ranks
or scheduling events. Reordering the input has no effect.

To do and In progress are pending. Include Campus assignments. For Personal
repeat series use the active occurrence, or the first occurrence before the
series starts. Exclude completed occurrences and archived tasks.

Compare these keys in sequence, advancing only on a tie.

| Key | Earlier in the list |
| --- | --- |
| Deadline group | Overdue, due today, due later, undated |
| Priority | High, Normal, Low |
| Deadline | Earlier local date, then earlier instant. Timed deadlines precede untimed deadlines on that date. |
| Duration | Shorter estimated effort in minutes, then missing estimates |
| Task ID | Ascending, case-sensitive Dart string order |

An exact deadline becomes overdue just after its instant. A date-only deadline
becomes overdue on the next local day. During a repeated daylight saving hour
the actual instants determine timed order. Scheduled event length never fills
in a missing estimate. Titles, creation order and the current list position
have no weight.

The SRS leaves precedence open. These rules retain the existing
[Personal ordering](personal-task-order.md) across modes. The clock updates
every minute and on resume. **Refresh order** reloads the current account's
tasks and checks the current time immediately. The offline demo uses UTC
when no zone is configured. Failed reads show an error with retry for
recoverable failures. A successful empty result offers **New task**.

## Manual verification

1. In an empty Campus account, create **Outline** due yesterday with Low
   priority and 60 minutes of effort. For today create **Read** with High
   priority and 40 minutes, **Quiz** with High priority and 10 minutes, and
   **Review** with Normal priority and 5 minutes. Leave **Later** undated.
2. Open Task order. Expect Outline, Quiz, Read, Review, Later. Refresh and
   reopen the app with the same account on the same day. Expect the same
   ranks. Verify that the original task list and calendar remain unchanged.
3. Change Quiz to 50 minutes. Read should now precede Quiz. Complete Outline
   and confirm it disappears. Set identical priority, date and estimate on
   Read and Quiz. Their relative order must stay fixed across refreshes.
4. Switch to Personal and verify that the Campus tasks are absent. Repeat
   with another user. On an empty list choose New task and check the mode.
5. With the network disabled, refresh a signed-in list. Verify that the
   error is distinct from an empty result. Reconnect and retry.

## Automated checks

Run from `TheCode`. The Android test uses local Firebase emulators.

```sh
flutter test test/features/shared/tasks/task_order_test.dart test/features/personal/task_order_test.dart test/features/personal/suggested_order_widget_test.dart
firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/personal_task_order_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
