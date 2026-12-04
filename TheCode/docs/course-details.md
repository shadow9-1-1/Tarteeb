# FR-C02: Campus course details

In a signed-in Firebase workspace, open Campus → Courses → a course. The route
`/campus/courses/{courseId}` now displays a dedicated detail page instead of a
filtered dashboard. The credential-free Phase 1 sample remains unchanged.

## Behavior

- The header displays the saved course code, title, term, instructor, room,
  color and optional credits. Existing edit/archive controls remain available.
- Assignments are all non-archived Campus tasks whose `courseId` equals the route
  ID, including completed, overdue, unscheduled and distant-future assignments.
  Due dates sort first, undated items last; stable IDs break ties. Within the same
  local day, timed deadlines precede date-only deadlines. Each card shows status,
  priority, deadline and a derived overdue label, and opens that exact assignment.
- Upcoming events use the established dashboard window: the next seven local
  calendar days, including ongoing events. This section contains linked task
  deadlines, weekly class occurrences, and calendar entries linked directly to the
  course or indirectly through its tasks/meetings. Explicit calendar overrides
  replace matching generated occurrences. Completed/archived sources, expired
  events, unrelated events and Personal records are excluded.
- Instants display in the account time zone; date-only deadlines retain their
  calendar date. Overdue/event visibility is deterministic and never writes data.
- Loading, retryable failure, missing course, no assignments, no upcoming events
  and archived course states are distinct. An archived course remains addressable
  by its stable ID and lists retained assignments, while upcoming events are hidden.

## Persistence and refresh

`courseDetailRecordsProvider` uses the existing authenticated `PlanningRepositories`
and server-only Firestore store. It first fetches the Campus course by stable ID,
then fetches the owner's profile and queries tasks, meetings and calendar events
with `mode == campus` and `archived == false`. These queries remain under
`users/{uid}`. No new rules, indexes, fields or duplicated course data are needed.
The current repository contract loads the owner's active Campus collections;
`CourseDetailCalculator` selects the course's direct and indirect links by ID.
Course codes and titles never determine membership.

Missing courses do not trigger related-record queries. Owner consistency is checked
before constructing a snapshot, and late results from replaced sessions cannot
populate the next account. Failed loads do not display old data as current or
masquerade as empty collections.

The page reloads on Refresh, app resume and returning from an assignment. Existing
acknowledged Campus mutations invalidate its snapshot; Personal mutations do not.
Minute ticks and time-zone preference changes recompute labels and upcoming events
without querying or writing records. Navigation/restart rebuilds the page from
persisted Firestore documents.

## Automated verification

Verified on 2026-12-04: static analysis and formatting passed, all 15 new
unit/widget tests passed, and both Android integration scenarios passed against
local Auth/Firestore emulators. The full suite reported 393 passes and one
missing-shader asset failure in the existing feedback-state test while the Android
build was running; that test passed when rerun after the build, verifying all
394 cases. The manual scenario below is provided for repeatable product checks.

Run from `TheCode`:

```powershell
flutter analyze
flutter test
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/course_details_test.dart integration_test/courses_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

The focused tests cover assignment completeness and ordering, identical course
codes with different IDs, calendar link resolution and deduplication, account time
zones, archived/missing courses, query scope, mutation refresh, failed reads, late
owner responses, assignment navigation and returning to refreshed records. Widget
tests cover light/dark 320-pixel layouts at 3× text size. The native integration
scenario seeds fictional Firestore data, opens the course through its list, completes
an assignment, returns and restarts the app, then checks another course, Personal
mode and a second owner. The FR-C01 integration scenario also checks that the new
detail route retains working edit/archive behavior.

## Manual verification scenario

1. Run the development app with Auth/Firestore emulators and `config/emulator.json`.
   Sign in and create two courses with the same code and different terms.
2. Seed Campus tasks with each course's document ID as `courseId`. For the first
   course include completed, overdue, due-today, future and undated tasks. Also seed
   a Personal task, an unlinked Campus task and an archived task. Use
   `test/support/course_details.dart` as the schema-valid fixture reference.
3. Add a weekly meeting and a calendar event linked to the first course, plus a
   calendar override referencing that meeting. Use dates near the device clock.
4. Open the first course from Campus → Courses. Verify its header and assignment
   statuses/deadlines. Completed, future and undated assignments must appear;
   unrelated, Personal and archived tasks must not. Check due ordering and the
   account time-zone label.
5. Check Upcoming events. Verify the displayed seven-day window, one occurrence
   for the overridden meeting, ongoing labels where applicable and no unrelated
   events. A date-only deadline must keep its calendar date.
6. Open an assignment, complete or edit it, then use Android Back to return to the
   course. Verify its updated assignment card. Navigate away/back and restart the
   app; verify the same saved course and assignment state.
7. Open the other course with the same code; verify it only lists its own records.
   Switch to Personal, then sign into a second account; neither should expose the
   first owner's course details.
8. Try a missing course ID. Verify Course not found with navigation back to Courses.
   Stop Firestore, select Refresh and verify a connection error rather than empty
   lists. Restart Firestore and Retry. Archive the course and reopen its link;
   retained assignments remain visible and the archived notice replaces events.
9. Repeat on a small phone at large text size in light and dark themes; all content
   and navigation controls must remain readable and reachable by scrolling.
