# FR-P16 · Personal Eisenhower matrix

## Decision record before implementation

The SRS asks for an urgent/important task view without specifying the cutoffs.
Use the same open Personal tasks and local deadlines as Suggested order.
A task is urgent when due today or overdue, and important when its saved
priority is High. Later and undated tasks are not urgent. Normal and Low
priorities fall in the less important row. Changing an input uses the
existing task form and its validation.

| Review | Decision |
| --- | --- |
| Provider and licensing | Compute locally with the existing Flutter and timezone (BSD-3-Clause), Riverpod and go_router (MIT and BSD-3-Clause respectively) dependencies. No new packages, data provider, licensed content or remote service. |
| Permissions | Use the existing signed-in owner's task repository and profile time zone. No new platform permissions, Firestore collections, rules or indexes. |
| Privacy | Derive each quadrant in memory. Store only explicit edits through existing task actions. No task content sent to another person, logged or exported. Delegate and Reconsider are suggestions only. |
| Feasible acceptance | Show all four groups and counts on Personal, open a task, change priority or deadline, and complete it. Verify midnight and repeating tasks, load failure and retry, reload, account isolation, Arabic layout and no Campus entry. Use fictional tasks and Firebase emulators for persistence tests. |

## How it works

Open **Eisenhower matrix** on the Personal dashboard or under **Personal
tasks**. The dashboard summarizes all four counts. Tap a quadrant to focus
on its tasks. Tap it again or choose **Show all quadrants** to clear the
filter. The filter is local to the view. **All tasks** also shows completed
tasks, which can be reopened.

[Android preview with the Delegate filter selected](screenshots/personal-eisenhower.png)

| Priority | Overdue or due today | Later or undated |
| --- | --- | --- |
| High | Do now | Schedule |
| Normal or Low | Delegate | Reconsider |

The [Suggested order](personal-task-order.md) calculation supplies the
order within each group. Only active To do and In progress tasks appear.
Repeats use the current occurrence. A date-only deadline stays on its
calendar date. Timed deadlines use the profile time zone. The demo falls
back to UTC. The clock updates each minute and on resume. **Refresh**
reloads saved tasks. Opening or filtering the matrix makes no writes.
The checkbox saves a completion through the ordinary task workflow.

## Manual verification

1. In a fresh development account, open Personal tasks and add the following
   examples. Use High for **Pay bill** due today and **Plan trip** due
   tomorrow, Normal for **Pick up parcel** due yesterday and Low for
   **Sort photos** with no date. Create a separate Campus task.
2. On the Personal dashboard check for one task in each quadrant. Open the
   matrix and compare the four groups with the table. Select **Schedule**,
   open **Plan trip**, then go back and verify the selection. Clear it.
3. Edit **Plan trip**. Try an impossible date and verify validation, then
   save today's date. Reopen the matrix and verify two tasks under **Do now**.
   Mark **Pay bill** complete. Confirm its removal, including after restart.
4. Switch to Campus, then sign in as another owner. Verify the Campus task
   never appeared in the matrix, Campus has no matrix entry and the second
   owner cannot see the original tasks.
5. Reopen the first account, change the display language to Arabic and
   increase text size. Verify readable RTL labels and accessible controls.
   Leave a High task due tomorrow, cross local midnight and resume the app.
   Expect it under **Do now**. Check that completing a daily occurrence
   hides only that occurrence.

## Automated verification

Run from `TheCode` with an Android emulator and the local Firebase CLI.

```powershell
flutter analyze --no-pub
flutter test --no-pub test/features/personal/eisenhower_matrix_test.dart test/features/personal/eisenhower_widget_test.dart
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-tarteeb "flutter test --no-pub integration_test/personal_task_order_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
