# FR-C06: Display assignments sorted by due date and course

In a signed-in Firebase Campus workspace, select **View assignments** from Campus
tasks, a course detail page, or the Campus dashboard. The assignment list includes
all statuses of non-archived, course-linked Campus tasks. Generic unlinked tasks
remain in the task list. Personal mode has no assignment list action or route.
The credential-free demo explains that assignments require a signed-in workspace.

## Ordering

- **Due date** (default): earliest calendar deadline first, then course, then
  stable task ID. Undated legacy assignments come last.
- **Course**: case-insensitive course code, term and title, then stable course ID;
  within each course, earliest deadline first, followed by undated assignments.
  Stable task IDs break remaining ties. Identically named courses remain separate.
- Timestamp deadlines use the account time zone. Date-only deadlines keep their
  calendar date and follow timed deadlines on the same day. The course detail page
  uses the same deadline comparator.
- Archived courses retain their labels and assignments, with an Archived label.
  Missing course records retain their assignments with an Unavailable course label
  and no course navigation action. They sort after known courses in Course order.

The sort choice is encoded as `/campus/assignments?sort=dueDate` or `?sort=course`.
Opening the same URL after reload restores the order, including after a sign-in
redirect. Back from a pushed assignment/course detail retains the selected sort
and refreshes the data. A new visit without a sort parameter defaults to Due date;
this is deterministic URL state, not a saved account preference. Unknown sort
values fall back to Due date; unrelated redirect query parameters are discarded.

## Data and interaction states

The list uses the existing server-only `users/{uid}/tasks` query filtered to
`mode == campus` and `archived == false`. It resolves each distinct linked course
ID once through the same owner's course repository, including archived courses,
and reads the owner's profile for the time zone. Sorting runs deterministically
over this snapshot and does not issue another query. No new collection, field,
Firestore index, or security rule is needed.

Loading, read failure with Retry, and an empty assignment list have distinct
states. A failed course read fails the list instead of silently inventing an
unavailable label. Refresh, app resume, return from detail, and acknowledged
Campus changes reload the snapshot. Changing time-zone settings recomputes the
order. Repository replacement on account changes prevents old pending reads from
populating the new account. All links use stable IDs, never course labels.

## Automated verification

Verified on 2026-12-04: all 425 unit/widget tests and the Android FR-C06
integration scenario passed against local Auth/Firestore emulators. Static
analysis, formatting and `git diff --check` passed.

Run from `TheCode`, with Flutter builds/tests sequentially:

```powershell
flutter analyze
flutter test
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/assignment_sorting_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

Focused tests cover date/course order, stable ties, time zones, missing and
archived courses, excluded records, URL restoration and sanitization, owner
isolation, pending account replacement, query reuse, revisions, read errors,
navigation, and small screens at large text size in both themes. The Android
scenario uses real Auth/Firestore emulators and the production app composition.

## Manual verification scenario

1. Start local Firebase emulators, run the development app with
   `config/emulator.json`, and sign in. Create CS101 in Fall and Spring, then MA101.
2. Create assignments with mixed deadlines: CS101 Fall on January 3, CS101 Spring
   on January 2, and MA101 on January 1. Use the same year and include different
   statuses. Add a generic Campus task and a Personal task.
3. Select View assignments. Confirm January 1, 2, 3 order; generic and Personal
   tasks are absent. Confirm title, course/term, due date, status and priority.
4. Select Course. Confirm CS101 Fall, CS101 Spring, MA101 order, with due dates
   ascending within each course. Add equal-deadline assignments and verify that
   repeated refreshes preserve their order.
5. Open an assignment, then use system/browser Back. Confirm Course remains
   selected. Reload the same URL (or reopen its saved deep link after restarting)
   and confirm the same order and saved records. Edit a due date or course code,
   then return or Refresh and confirm the new position.
6. Archive a course and refresh. Confirm its linked assignments remain, labeled
   Archived. If testing migrated data with no deadline or a missing course, verify
   No due date / Unavailable course labels and the ordering described above.
7. Stop Firestore and refresh. Confirm an error with Retry, not an empty list.
   Restart it and retry. Switch to an empty second account and verify no first-account
   assignments appear. Check Personal tasks has no View assignments action.
8. Repeat sorting and opening an assignment at large text size on a small phone,
   in light and dark themes. Controls and rows must remain reachable by scrolling.

This scenario is provided for interactive verification; automated emulator tests
are recorded separately from manual checks.
