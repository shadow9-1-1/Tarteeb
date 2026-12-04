# FR-C01: Campus course management

In a signed-in Firebase workspace, open Campus → Courses → Add course. Open a
course to edit or archive it. These controls are Campus-only; the credential-free
Phase 1 sample workspace remains read-only.

The form requires code, title, term, instructor and a six-digit hex color (with a
default color). Credit value is optional, finite and between 0 and 30, including
fractions. Text is trimmed; limits match the existing schema: code 24, title 160,
term 80, instructor 120 characters. Existing records with blank instructors remain
readable; editing them asks for an instructor. Existing room values are preserved.

The existing `CourseDocument`, codec and owner-bound repositories persist to
`users/{uid}/courses/{id}`. Firestore allocates an ID once per draft; edits never
derive identity from code or term. Repeated codes across terms are allowed.
Active queries filter `mode == campus` and `archived == false`. Existing indexes
and security rules cover these queries, field validation and owner isolation.

Archive confirmation checks active direct links through the existing owner/mode
queries for tasks, meetings, focus sessions and calendar events, matching
`courseId` or the calendar course `sourceId`. Counts are a snapshot, not a locked
inventory. The prompt explicitly preserves all linked records, including archived
and indirect links. A failed check blocks confirmation until a successful retry.
Archiving updates only the course; no cascading writes or hard deletes occur.
The course disappears from active lists and remains retrievable by its stable ID.

The form retains input on failure, disables submission while saving and closes
only after acknowledgement. An uncertain response blocks another write and offers
“Check saved course” using the same ID. A matching server record completes the
operation; an absent new draft permits retry; a different saved version must be
reopened. Account replacement hides the old draft and blocks its submission.
Course updates compare `updatedAt` inside the existing Firestore transaction to
reject stale editors and archives instead of overwriting newer fields.

## Automated verification

Verified on 2026-12-04: `flutter analyze` reported no issues; all 379 unit/widget
tests passed, including 11 focused course tests; the Android course integration
scenario passed against the local Auth/Firestore emulators. Formatting and
`git diff --check` passed. The manual steps below are provided for repeatable
product verification; they are not a claim of a separate manual test run.

Run from `TheCode`:

```powershell
flutter analyze
flutter test
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/courses_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

The unit/widget cases cover field limits, optional and fractional credits, stable
identity, preservation of room and linked IDs, validation feedback, pending saves,
failed saves, uncertain acknowledgements, archive/cancel/retry, account changes,
and a 320-pixel viewport at 3× text size. The integration scenario uses only Auth
and Firestore emulators and exercises the live app create/reopen/edit/archive flow,
server timestamps, unique IDs, linked assignment/meeting preservation, stale update
rejection, Personal mode exclusion, and denied reads from another account.

## Manual verification scenario

1. Start the Firebase emulators and run the development app with
   `config/emulator.json`. Sign in and open Campus → Courses.
2. Select Add course. Submit blank fields and confirm inline errors. Enter
   `SWAPD402`, `Application Development`, `Fall 2026`, an instructor and `#6750A4`.
   Try `NaN`, `-1` and `31` credits and confirm rejection. Leave credits blank and
   save; confirm the course appears with its selected color.
3. Restart the app and reopen the course. Edit the code/title and set credits to
   `3.5`; save, reopen, then clear credits and save. In the emulator UI, confirm
   the document ID and creation timestamp never changed.
4. Seed a Campus task and meeting whose `courseId` is that document ID (or use the
   integration fixture). Open Archive course and verify their counts and the
   explanation that links are preserved. Cancel; the course must remain active.
5. Confirm Archive. Verify the course disappears from active lists, its document
   has `archived: true`, and the linked task/meeting documents are unchanged. Open
   the old course link and confirm its archived state has no edit/archive action.
6. Stop the Firestore emulator before loading a course or checking archive links.
   Verify safe error feedback and Retry. Restore it and retry. During a failed
   save, verify the draft remains and no success is claimed. If the result is
   uncertain, use Check saved course before attempting another write.
7. Switch to Personal and confirm there are no course management controls. Sign
   into a second account and confirm the first account’s courses are absent.
8. Repeat the form and confirmation at large system text size on a small phone;
   fields and actions must remain reachable by scrolling.
