# FR-P15 — Personal quick notes

Use **Personal → Quick notes → New note**. Enter up to 10,000 characters.
Leave **No task** selected to save an independent note, or choose a Personal
task. **Notes for this task** on a task opens its notes and preselects that
task for new notes. Several notes can link to the same task. The task
description is separate. A repeating task has one shared set of notes.

The dashboard previews the two most recently saved notes. The full list
sorts by server update time, with document ID breaking ties. Times use the
profile zone, with UTC as the fallback. An archived task leaves its notes
readable. Use **Edit note** to remove or replace an unavailable link.
Saving uses the same document ID on retries and checks the saved version
before accepting an uncertain write. A stale edit must be reloaded.

Signed-in data lives under `users/{uid}/quickNotes/{id}`. Deploy the updated
`firestore.rules` through the normal release process before enabling the live
client. Existing task documents require no migration. Demo notes last for
the current session.

## Manual verification

1. Sign in as A and create a Personal task called Paint with a description.
   Create a Campus task called Exam. Return to Personal and open Quick notes.
2. Choose New note. Try spaces only and verify the error. Enter two lines,
   leave No task selected and save. Confirm the lines and Independent note label.
3. Add another note. Choose Paint and verify Exam is absent. Save and open
   Paint from the note. Verify the description is intact. Choose Notes for
   this task and add one more note. Only the two linked notes should appear.
4. Open All notes, reload the app and verify all three notes. Check the
   latest two on the dashboard. Rename Paint and confirm the link reflects
   the new name. Remove the task, refresh notes and check that its notes
   remain readable. Edit one, choose No task and verify it stays independent.
5. Check Campus and sign in as B. Verify neither exposes A's notes. Sign
   back in as A and verify the saved changes.

## Automated checks

Run from `TheCode` with the local Firebase CLI and an Android emulator.

```sh
flutter test test/features/personal/quick_note_test.dart test/features/personal/quick_note_widget_test.dart test/features/shared/planning
npm --prefix test/firestore_rules test
firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/personal_quick_notes_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
