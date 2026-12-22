# FR-C16 · Assignment subtasks

In Campus, open a course and select **Add assignment**. Choose **Add subtask**
for each step. On an existing assignment, use **Edit task** to add, rename or
remove steps. Save the assignment before checking off work in its detail view.
Course details, the assignment list and Campus tasks also show the completed count.

![Sample assignment with two of four subtasks completed](screenshots/assignment-subtasks.png)

## Behavior and storage

- Each course-linked Campus task supports up to eight subtasks with nonblank
  titles of up to 160 characters, using the existing checklist limits.
  Duplicate titles are allowed because each step has its own stable ID.
- A completed step can be reopened. Checking the last step leaves the parent
  status unchanged. Marking the assignment complete also leaves its steps
  unchanged. Course completion metrics count the parent assignment once.
- The [task document](schema/firestore-schema.md) stores the optional
  `subtasks` field at `users/{uid}/tasks/{assignmentId}`. The existing
  owner-scoped Campus task query loads it along with the course ID.
  Personal checklists remain separate. General Campus tasks have no subtasks.
- Each toggle applies an explicit completion value to the latest saved
  version by ID. Unrelated edits retain newer progress. When another edit
  changed the same list, reload before replacing it.

## Manual verification

1. Sign in to a test account. In Campus, open a course and create a dated
   assignment with **Outline** and **Review**. Try a blank step first and
   verify that saving fails without losing the rest of the form.
2. Save and check **0 of 2 subtasks complete** on the course page. Open the
   assignment and check **Review**. Verify **1 of 2 subtasks complete**, an
   unchecked **Outline**, and unchanged parent status.
3. Open **Edit task**. Rename **Review** to **Peer review**, remove
   **Outline**, add **Submit**, and save. Check that **Peer review** stays
   completed while **Submit** starts unchecked.
4. Complete **Submit** and verify the parent stays open. Mark the parent
   complete, reopen **Peer review**, and verify the parent remains completed.
5. Switch to Personal and back, then restart the app. Check the same progress
   on the course page, in **View assignments** and in the detail view.
   Verify another account and unlinked Campus tasks do not show these steps.
6. Disconnect the local backend and try a toggle. Check for a save error
   without a false success. Reconnect and retry or reload. Remove all steps
   and verify the empty state returns.

## Automated verification

The Android test passed against local Auth and Firestore emulators. It created
a two-step assignment, checked the second step, verified the stored parent
status and step ID, switched modes, remounted the app and reopened the step.
The screenshot uses fictional data in the Flutter detail widget.

Run from `TheCode` with the local Android emulator ID.

```sh
flutter analyze
flutter test test/features/campus/assignment_subtasks_test.dart test/features/campus/assignment_subtasks_widget_test.dart test/features/campus/assignment_widget_test.dart
npm --prefix test/firestore_rules test
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/assignment_subtasks_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
