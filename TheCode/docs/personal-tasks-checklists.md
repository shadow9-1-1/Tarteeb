# FR-P02 — Dated Personal tasks and checklists

Personal tasks use the existing create, edit, completion/reopen and delete
screens. A task can contain an ordered checklist; its date applies to the whole
checklist. Checklist controls appear only in Personal mode. Campus retains the
shared task form without checklist controls.

## Behavior

- Add steps when creating or editing a Personal task. Step titles are required,
  trimmed and limited to 160 characters, with up to 8 steps per task. This bound
  keeps full task validation within Firestore's expression budget, including
  maximum tags and scheduling fields. Duplicate titles are allowed; stable
  unique item IDs distinguish the steps. Edit a step's title or remove it in the
  task editor. Removing all steps leaves an ordinary task.
- Toggle individual steps from task details. Checklist progress appears in the
  detail, task list and live Personal daily dashboard. Step completion and task
  status are independent: checking the last step does not automatically complete
  the task, and reopening a task does not reset its steps.
- The existing date form accepts valid Gregorian dates, including leap dates,
  permits past dates and supports clearing the date. Date-only deadlines stay on
  their chosen date across time zones. The daily dashboard includes due or
  scheduled tasks, retains their checklist progress, and derives overdue work
  after profile-local midnight without writing a new status.
- Saves disable fields and repeated submissions until acknowledgment. Invalid
  steps prevent the whole form from saving. Failed saves retain the draft;
  cancelling a changed draft requires explicit discard. Step toggles keep the
  last acknowledged state until saved, show failures and offer explicit retry.
  Reload is available if a record changed or was deleted.

## Storage and concurrent edits

Firebase builds persist the optional `checklist` map inside the owner's task
document at `users/{uid}/tasks/{taskId}`. It contains `items`, a map keyed by stable
item IDs with `title` and boolean `completed` values, and `order`, a list containing
every item ID exactly once. This preserves the editor's order and prevents
ambiguous item identities.
Legacy documents without the field decode as an empty
checklist. Existing task deletion archives the parent and removes the checklist
from active views. No extra collection or migration is needed.

Task and checklist creation/editing save atomically. Item toggles run a
transaction against the latest task, change only the selected item and audit
timestamp, and preserve newer titles, notes, dates and other steps. They set an
explicit boolean, so retrying cannot double-toggle a step. Missing, archived,
wrong-mode and stale-session targets are rejected.

Structural checklist edits compare the loaded checklist with the latest one.
If another device changed it, the entire edit fails with a conflict instead of
overwriting that change. An identical already-saved result is accepted for an
idempotent retry. Editing only task fields preserves a newer checklist. A
conflict keeps the draft; **Reload task** asks before discarding it and fetches
the latest saved task.

Firestore rules validate mode, ownership, size, item shape, title length,
boolean completion and unique valid IDs even for direct SDK writes. Deploy the
updated `firestore.rules` with this app version before enabling the feature on
live Firebase. This task only changes local rules; it does not deploy them.
The Firebase-disabled demo remains session-only, as labelled in the app.

## Automated verification

From `TheCode/`:

```sh
flutter analyze
flutter test test/features/personal test/features/shared/tasks test/features/shared/planning/data/document_codec_test.dart test/architecture
flutter test test/app/task_flow_test.dart test/app/task_validation_test.dart test/app/task_completion_test.dart
cd test/firestore_rules
npm test
```

From `TheCode/`, with an Android emulator running:

```sh
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/personal_checklist_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

The native test uses synthetic emulator accounts and refuses live configuration.
It creates a dated checklist through the form, verifies blank-step validation,
toggles/reopens steps, edits/removes steps, changes the date, recreates the app,
checks transaction conflict behavior, deletes the parent and verifies mode and
account isolation. Unit/widget tests also exercise immutable snapshots, legacy
decoding, invalid dates, pending/failed saves, explicit retry, draft discard and
narrow light/dark layouts at 3x text scale.

## Verification results (2026-12-04)

- `flutter analyze`: no issues.
- Focused Personal/shared-task, codec, task-flow and architecture suites: 99 tests passed.
- Firestore emulator rules suite: 58 tests passed, including every checklist size
  from zero to eight, malformed/unauthorized writes, and creating/updating a full
  checklist alongside ten tags, a category, a leap-day deadline and a schedule.
- Android API 37 integration test: passed against local Auth/Firestore emulators.
  App recreation and explicit server reads verified persistence; concurrent edits,
  deletion and account/mode isolation were also exercised.
- The scenario below is provided for manual QA; it was not separately executed
  as a complete manual run. No live Firebase rules or app deployment was performed.

## Manual verification scenario

1. Run a Firebase emulator build, sign in and select Personal. From the daily
   dashboard, choose **Add task**. Enter a title and today's date.
2. Add a checklist item and leave it blank. Tap **Create task**; verify the inline
   error and that no task was created. Enter a step title, add a second step and
   save. Verify the list says **0 of 2 checklist items complete**.
3. Open the task and check one step. Verify **1 of 2** in the detail, task list
   and daily dashboard. Restart the app and verify that date, steps and checked
   state remain. Uncheck the step and verify the progress decreases.
4. Edit the task, rename one step, remove the other and change its date to
   tomorrow. Save, then verify it leaves today's daily list but remains in
   Personal tasks. Set a past date and verify the overdue indication.
5. Complete/reopen the whole task and verify checklist states are unchanged.
   Remove all steps through **Edit task** and confirm the task still exists.
6. Disconnect the emulator service during a save. Verify draft retention or an
   unchanged step state with clear failure feedback. Reconnect and explicitly
   retry. Confirm duplicate taps during a pending request do not duplicate work.
7. Open an editor on one client and modify the checklist from another client.
   Attempt a structural edit from the first client. Verify conflict feedback and
   that **Reload task** requires confirmation before discarding the draft.
8. Switch to Campus; verify the task and checklist controls are absent. Sign in
   as a different account and verify the first account's task is inaccessible.
9. Delete the Personal task, cancel the first confirmation, then confirm on a
   second attempt. Restart and verify the task remains absent. Repeat the flow
   with large text and dark theme to check readability and scrolling.
