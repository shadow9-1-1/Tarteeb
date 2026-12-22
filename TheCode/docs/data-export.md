# FR-S23 · Portable data export

## Decision record before implementation

The SRS specifies a portable format without prescribing a file type. Use a
single UTF-8 JSON file with a version, UTC export time, stable record IDs and
the existing planning schema. Offer it from signed-in Preferences in either
workspace. Include the account email, private profile and preferences, both
modes, archived records, nested habit history and this device's saved reminder
choices. Exclude unsaved drafts, in-progress timer state, alarms, caches,
credentials, tokens and other owners. Course links remain links. Active
courses include [file metadata](course-files.md) under `materials`. Use
**Save a copy** in Campus for the original bytes. Private storage keys and
file contents are excluded from JSON.

| Review | Decision |
| --- | --- |
| Provider and license | Reuse the project's [Firebase Auth](https://pub.dev/packages/firebase_auth/license) and [Cloud Firestore](https://pub.dev/packages/cloud_firestore/license) Flutter clients (BSD-3-Clause) under the existing Firebase service terms. Use [file_picker 13.6.3](https://pub.dev/packages/file_picker/license) (MIT) for the system save dialog or browser download. Retain package notices in the Flutter license bundle. No new hosting or conversion provider. |
| Permissions | Use existing owner-only reads and the user-initiated [saveFile](https://pub.dev/documentation/file_picker/latest/file_picker/FilePicker/saveFile.html) action. Request no broad storage, contacts, media or notification access. Keep Firestore rules unchanged. |
| Privacy | Explain the unencrypted contents before saving. Prepare in memory, recheck the login before file handoff, discard on dismissal or session change and never log contents or paths. The selected destination may sync files elsewhere. Copies outside Tarteeb survive sign-out and account deletion. |
| Feasible acceptance | With connectivity, a signed-in owner can save one parseable file even with no planning records. Require confirmed reads throughout. Fail without handing off a partial result. Support cancellation and manual retry. Report native picker confirmation separately from a browser download request. Verify the saved copy after navigation and restart. |

Reads span multiple queries and incur normal Firestore reads including one
query per habit. Concurrent edits can appear at different points in the file.
The export is intended for accounts that fit in device memory. The OS or
browser controls file handling after handoff.

## File contents

The current [Firebase bootstrap](../lib/app/firebase_bootstrap.dart) supports
signed-in Android builds only. Preview sessions have no account export.
Open **Preferences → Your data → Export my data**. Once preparation finishes,
choose **Save JSON file**. The suggested filename contains a timestamp and
no account identifier. Preparing again reads the latest saved data.

Version 1 has top-level `formatVersion`, `exportedAt`, `email`, `profile` and
`deviceReminders` fields. It includes an array for each planning collection,
even if empty. These are `tasks`, `courses`, `courseResources`, `meetings`,
`habits`, `goals`, `projects`, `quickNotes`, `routines`, `focusSessions` and
`calendarEvents`. Each habit includes a `completions` array with local dates,
time zones and completion flags, including undone entries.

Each record includes its `id` alongside the [schema fields](schema/firestore-schema.md).
Instants use ISO 8601 in UTC. Date-only values keep their local calendar dates.
Device reminders contain the source, lead minutes and minute of day. They
exclude removed entries and the device's internal alarm IDs. Leaving the screen
discards an unsaved export. The app keeps no export history or restore command.

## Manual verification scenario

1. Use the Android development build with disposable Auth and Firestore
   emulators. Create accounts A and B. Give A a Campus task with a reminder,
   a Personal task with non-English text, an archived record, and a habit with
   completion history. Leave B's workspace empty.
2. In A's Campus Preferences edit a name without saving. Prepare an export,
   cancel it and check the draft remains. Prepare again, choose **Save JSON
   file** and cancel the system dialog. Confirm there is no success message.
3. Repeat from Personal and save to a private test folder. Check for one
   file and no broad storage prompt. Leave Preferences and restart the app.
   Parse the file with a local JSON reader. Verify A's saved name, both modes,
   IDs, archives, text, reminder and history. Check that no credentials or B
   records are present.
4. Disconnect after Preferences loads and try again. Verify that no partial
   file is offered. Reconnect and retry. Sign out with a prepared file, sign
   in as B and check that B must prepare a new export. Verify B's profile and
   empty arrays. Remove the test copies when finished.

## Automated verification

Run from `TheCode/` with the pinned Flutter SDK, the Firebase CLI dependencies
in `test/firestore_rules` and a disposable Android emulator.

```powershell
flutter analyze --no-pub
flutter test --no-pub test/features/shared/data_export test/features/shared/planning test/architecture test/features/shared/account_deletion test/features/shared/settings
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-tarteeb "flutter test --no-pub integration_test/data_export_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

The integration test substitutes the system dialog at the Android method
channel, writes the supplied bytes to a temporary file and reads them back
after navigation. The manual scenario covers the real destination picker.

## Verification on 2026-12-22

Flutter analysis passed. All 913 tests in `flutter test --no-pub` passed,
including ten export unit and widget tests.
The integration test passed on `Medium_Phone_API_37.0` with disposable Auth
and Firestore emulators. It checked both workspaces, an archived task,
habit history, a device reminder and a second account with no planning data.
In a separate check on the same emulator, the native picker returned a
cancellation, then saved a synthetic JSON file to Downloads. Reading it
back confirmed that the Arabic text and emoji survived. These checks used
no production accounts or physical devices.
