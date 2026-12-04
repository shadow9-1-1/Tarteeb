# FR-C05: Create course-linked assignments

In a signed-in Firebase Campus workspace, use **Add assignment** on an active
course's detail page, or **New assignment** in Campus tasks. The course-specific
route preselects that course; the general route requires an explicit selection.
Both routes are protected by the existing authentication/navigation gates and are
unavailable in Personal mode. The credential-free sample remains read-only for
course-linked assignments.

The form requires an active course, a nonblank title (maximum 160 characters), and
a valid calendar due date in `YYYY-MM-DD` format. Keyboard and calendar-picker
entry are available; past dates are allowed and are displayed as overdue using
the account's time zone. Status supports To do, In progress and Completed;
priority supports Low, Normal and High. Notes are optional (maximum 10,000
characters). Text is trimmed before saving. Course labels include code, title
and term; their underlying values are stable document IDs.

## Persistence and ownership

Assignments use existing `TaskDocument` records under `users/{uid}/tasks/{id}`,
with `mode: campus`, `courseId`, `dueDate`, `status` and `priority`. There is no
duplicate assignment collection. A single repository-allocated ID is retained
through retries. Successful writes invalidate the Campus planning revision,
refreshing both the course detail page and shared task list. The form returns to
the selected course only after server acknowledgement; saved records survive
navigation and app recreation.

The course picker uses the existing server-only owner-scoped course query with
`mode == campus` and `archived == false`. Draft validation rejects course objects
belonging to another owner. `OwnerDocumentStore` resolves the course under the
current owner's path in its creation transaction and rejects missing, wrong-mode
or archived targets. Firestore rules independently enforce same-owner/same-mode
links and now require an active course for new linked tasks. Existing assignment
updates continue to work after their course is archived, preserving historical
links. No new index or schema field is required. Rule changes are local source
changes validated against emulators; this feature does not deploy live rules.

Generic tasks retain their existing optional course/deadline schema, including
historical unscheduled course-linked tasks. The dedicated assignment creation
flow requires both course and due date.

## Interaction states

- Loading or failed course reads disable submission; Retry retains entered text.
- No active courses shows a link to Courses. An unavailable preselected course is
  never silently replaced with another course.
- Pending saves disable duplicate submissions, editing and cancellation. Failed
  writes retain the draft and ID. Refresh courses can recover from a stale picker
  without clearing other input.
- An uncertain response disables resubmission and offers **Check saved assignment**.
  A matching record completes the operation without another write; an absent
  record allows an explicit retry using the same ID. Different saved data requires
  review instead of automatic overwrite.
- Cancel and system Back confirm discarding unsaved changes. Account replacement
  removes the old draft; late acknowledgements cannot navigate or report success
  in the replacement account.

## Automated verification

Verified on 2026-12-04: `flutter analyze` reported no issues; all 409 unit/widget
tests, all 47 Firestore security tests, and the Android FR-C05 integration scenario
passed. Formatting and `git diff --check` also passed. The manual scenario below
is provided for interactive verification; it is not claimed as a separate manual run.

Run from `TheCode`; run Flutter builds/tests sequentially to avoid shared asset
build interference:

```powershell
flutter analyze
flutter test
```

From `TheCode/test/firestore_rules`, run `npm test`. For native verification:

```powershell
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/assignments_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

Focused tests cover validation, owner checks, stable retry IDs, acknowledged and
uncertain writes, course selection, error/empty states, draft cancellation, session
replacement, deep-link protection and 320-pixel layouts at 3× text scale. The
native scenario creates from both entry points, checks course/task-list visibility
and reload, rejects foreign links through both repository and raw Firestore writes,
and archives a course after the form loads to verify the transactional recheck.

## Manual verification scenario

1. Start local Auth/Firestore emulators and run with `config/emulator.json`. Sign
   in and create two courses with the same code and different terms.
2. Open the first course and select Add assignment. Confirm it is preselected.
   Submit blank fields and then an invalid date such as `2027-02-30`; no record
   should be written. Enter a title and valid due date, choose In progress and High,
   then create the assignment.
3. Verify the assignment appears under that course with the selected date, status
   and priority. Open Campus tasks and verify the same assignment appears. Restart
   the app and confirm both views still show it.
4. From Campus tasks, select New assignment and explicitly choose the second
   course by term. Save a second assignment and verify it belongs only to that
   course. Personal tasks must show neither assignment nor a New assignment action.
5. With an assignment form open, archive its selected course from another client.
   Attempt to save. Verify the operation is rejected, the draft remains, and Refresh
   courses removes the archived option without silently selecting another.
6. Stop Firestore before loading courses or saving. Verify safe failure feedback,
   retained input, and explicit retry/check-saved behavior after service returns.
   Repeated taps during a pending write must not create duplicates.
7. Enter a title, cancel and choose Keep editing; confirm the draft remains. Cancel
   again and discard. Repeat using Android Back. Switch accounts and confirm the
   old draft and the other account's courses are not exposed.
8. Repeat at large text size in light and dark themes on a small phone. Verify all
   selectors, date input and actions remain reachable by scrolling.
