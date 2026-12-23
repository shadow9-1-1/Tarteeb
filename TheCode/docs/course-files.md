# FR-C15 · Course files

Android production currently offers links and notes only. The file picker
and file service are wired in Firebase development builds for testing.
Keep production attachments off until the bucket, private file service
and bucket-aware deletion worker are deployed and verified.

## Decision record before implementation

The SRS lists Firebase Storage for attachments, with access, file type and
size checks. It does not specify a byte limit. Accept one nonempty PDF,
JPEG or PNG per upload, up to **5 MiB (5,242,880 bytes)** inclusive. Check
the extension, type and file signature in the app and on the server. These
checks do not establish document validity or scan for malware.

| Review | Decision |
| --- | --- |
| Provider and licensing | Use the existing file_picker (MIT), FlutterFire Auth and Firestore (BSD-3-Clause), http (BSD-3-Clause), Firebase Functions SDK (MIT) and Firebase Admin SDK (Apache-2.0). Preserve notices. The hosted services are subject to Firebase terms. Only attach materials the user has permission to store. |
| Permissions | Use the system file chooser and save dialog. No camera, gallery or broad storage permission. The Function needs access to Auth, the app database and the configured private bucket. Deny client access to the bucket. |
| Privacy | Verify the Firebase ID token on every transfer and derive the owner from it. Require an active Campus course and no account deletion lock. Store metadata under the owner and course IDs and original bytes in a private bucket. No public links, local paths in records, or file content in logs. File contents can include personal metadata. Copies saved outside the app are controlled by the user. |
| Feasible acceptance | A signed-in Android user can select and confirm a file, see it after reopening the course and save the same bytes. Reject invalid, oversized, wrong-owner and archived-course operations. Verify with synthetic files and disposable emulators. Personal and the offline demo have no upload capability. |

Live use needs a provisioned [Cloud Storage bucket and Blaze plan](https://firebase.google.com/docs/storage/admin/start),
deployed rules and Functions. Use [verified ID tokens over HTTPS](https://firebase.google.com/docs/auth/admin/verify-id-tokens)
outside the local emulator. No live project, billing or device permission changes are part of local verification.

## User flow and persistence

In **Campus → Resources**, choose an active course. **Attach file** opens a
single-file system picker. Review the name, size and privacy notice before
choosing **Upload file**. Cancel discards the draft. The Android adapter
requests cleanup of the picker cache after reading. The app retains the
selected bytes in memory for confirmation and retry. A retry uses the same
file ID so a lost acknowledgement does not create a duplicate.

**Save a copy** downloads the original through the authenticated Function.
**Remove file** requires confirmation. The app checks the current login before
passing downloaded bytes to the save dialog. File names never select storage
paths. See the [schema](schema/firestore-schema.md#course-file). The app
rechecks the course when resumed and reloads metadata from the server.

## Provisioning and release

Use the project's private default Firebase Storage bucket. Review bucket
IAM and retention settings. Keep public grants disabled. The supplied
`storage.rules` denies all direct client access. Merge carefully if the
bucket serves other applications. The HTTPS Function uses the Admin SDK,
so its checks are required even with those rules deployed. Deploy Firestore
and Storage rules, the `courseMaterial` Function in `us-central1`, and the
updated `removeQueuedAccounts` worker before releasing the client. Ensure the
worker can list and remove this project's stored objects. Monitor rejected
transfers, storage use and queued deletion retries. No public download URL
or storage token is returned by the API.

## Manual verification

1. Start the development Android build with Auth, Firestore, Functions and
   Storage emulators. Sign in as test account A. Create two Campus courses
   with the same code in different terms. Choose the first under Resources.
2. Cancel the picker, then select a small PDF and cancel the review. No file
   should appear. Try an empty file, an image renamed to PDF and a file one
   byte above 5 MiB. Verify validation and the ability to choose again.
3. Upload a valid PDF, JPEG and PNG, including one Arabic filename. Confirm
   only one item appears for each upload. Interrupt connectivity and retry
   with the same selection after reconnecting. Check for duplicates.
4. Change the course title. Visit Personal and the other course. Neither
   should show the files. Restart, reopen the original course and use
   **Save a copy**. Cancel once, then save and compare with the original.
5. Switch to Arabic and verify the review, file names and actions. Sign in
   as B and check that A's materials are inaccessible. Return to A, cancel
   removal once, then confirm it. Refresh and verify the selected item is
   gone. Archive the course and check the old route is unavailable.

## Automated verification

Run from `TheCode` with dependencies installed under `functions` and
`test/firestore_rules`. Use a disposable Android emulator.

```powershell
flutter analyze --no-pub
flutter test --no-pub test/features/campus/course_files_test.dart test/features/campus/course_resources_widget_test.dart
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore,storage,functions --project demo-tarteeb "node --test functions/test/materials.integration.mjs"
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore,storage,functions --project demo-tarteeb "flutter test --no-pub integration_test/course_files_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

## Verification on 2026-12-22

Flutter analysis reported no issues. All 51 targeted Flutter tests and
101 Firestore rules tests passed. The backend integration test verified
the inclusive size limit, invalid types and filenames, retries, access
denials, archiving, removal and account cleanup. Functions ran under local
Node 24 with a Node 22 deployment target.

On `Medium_Phone_API_37.0`, the Android integration test uploaded a PNG
with an Arabic filename, checked isolation between two courses and Personal,
remounted the app, compared the retrieved bytes and removed the file.
Only the native chooser and save dialogs were substituted at the method
channel. The manual scenario covers those dialogs and a full process restart.
