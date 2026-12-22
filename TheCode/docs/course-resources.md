# FR-C14 · Course links and notes

In Campus, open **Resources** and choose an active course, or use **Links and
notes** on its details page. **Add resource** accepts a web URL, a text note or
both. Each item can be edited or archived independently. **Open link** hands
the URL to an external app. The text stays selectable if opening fails.
For PDFs and images on the same screen, see [FR-C15 course files](course-files.md).

![Course resources with fictional examples](screenshots/course-resources.png)

## Persistence

The [schema](schema/firestore-schema.md#course-resource) stores one document
per attachment under the signed-in user's `courseResources` collection.
Links to courses use immutable IDs. Saving requires a current account and
an active course. The app checks for stale edits and waits for the server to
acknowledge each change. The list shows the newest items first. Archived
courses and resources stay out of active lists. Personal has no resource route.

Release the accompanying Firestore rules and collection index before enabling
this feature on a live backend. Existing courses need no migration.

## Manual verification

1. Sign in to a test account. In Campus, create two courses with the same code
   in different terms. Open **Resources**, choose the first term and check
   that the empty list offers **Add resource**.
2. Try saving a blank form, then a URL such as `file:///local`. Verify each
   error leaves the draft open. Enter `https://example.org/reading?week=2#lab`
   and a two-line note. Save and check both appear together.
3. Add a note without a URL and another URL without a note. Open a link on
   a test device, then return. Edit one item, cancel an archive, and confirm
   a second archive. Check that only the chosen item disappears.
4. Open **Course details**, rename the course and return through **Links and
   notes**. Verify the remaining items. Switch to Personal, return to Campus
   and restart. Verify the same items are still present for that course.
5. Check the second term and a different account for isolation. Archive the
   original course and verify its resources cannot be edited from an old route.
6. With another active course, disconnect the local backend and refresh.
   Reconnect and retry. Confirm a failed save preserves the draft and an
   uncertain save offers to reload saved data before trying again.

## Automated verification

The Android integration test passed with local Auth and Firestore emulators.
It saved a link with a query and fragment plus a multiline note, read them
from Firestore, switched modes and remounted the app. A second course with
the same code in another term stayed empty. The screenshot uses fictional
records rendered by a Flutter widget test.

Run from `TheCode`. Substitute the local Android emulator ID as needed.

```sh
flutter analyze
flutter test test/features/campus/course_resources_test.dart test/features/campus/course_resources_widget_test.dart
npm --prefix test/firestore_rules test
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/course_resources_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
