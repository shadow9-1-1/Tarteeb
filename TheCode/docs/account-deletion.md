# FR-S22 · Account deletion

From **Preferences** in either workspace, choose **Delete account**. The
confirmation explains that deletion covers the entire account, both modes
and archived content. Enter the current password, check the acknowledgement
and choose **Permanently delete account**. Cancel or system Back before
submission keeps the current session and draft. The demo has no account to
delete.

The app [reauthenticates the signed-in Firebase user](https://firebase.google.com/docs/auth/flutter/manage-users#re-authenticate_a_user) and refreshes
the ID token. It never stores the password. A failed verification leaves the
account intact. Submission disables duplicate taps and dismissal. Only a
server-confirmed transaction or an existing server receipt counts as success.
After a lost acknowledgement the app checks for the same receipt. If it cannot
confirm the outcome, retrying targets the same request.

**Account deletion queued** means that the server has accepted the request.
Access is locked immediately. The app signs out, removes this owner's settings
cache, timer and reminder intentions, and cancels their device alarms. A cleanup
or sign-out error has its own retry and cannot resubmit the deletion. The app
does not claim to clear storage on other devices. A return attempt while the
request is pending cannot create a replacement profile.

## What gets removed

1. Firestore rules allow only a recent password-authenticated owner with an
   existing profile to create `accountDeletions/{uid}`. The maximum age of the
   authentication is five minutes. The document contains `confirmed: true`,
   `status: queued`, and server timestamps for `requestedAt` and `attemptAfter`.
   Clients can read only their own receipt. They cannot list requests, update
   them, remove them or directly hard-delete planning data.
2. The request blocks all client access under `users/{uid}`. The scheduled
   function `removeQueuedAccounts` checks for due work every five minutes.
   It claims up to 20 requests, each with a conditional write and a 15-minute
   retry delay. The request document ID is the only source of the UID.
3. The worker deletes that Firebase Authentication identity, removes private
   [course files](course-files.md) under the exact `courseFiles/{uid}/` prefix and recursively
   deletes `users/{uid}`. This includes the profile, tasks, courses, meetings,
   calendar events, focus sessions, habits and nested completions. The operation
   includes archived documents and descendants with missing parents. A missing
   Auth user is safe on retry. Partially removed trees remain blocked and queued.
   The worker uses [Firestore recursive deletion](https://googleapis.dev/nodejs/firestore/latest/Firestore.html#recursiveDelete).
4. Only after all removals succeed does the worker replace the request with
   `status: removed` and a retirement timestamp. This lock lasts two hours to
   cover [previously issued ID tokens](https://firebase.google.com/docs/auth/admin/manage-sessions).
   A subsequent run removes expired locks.
   Operators should monitor scheduler failures and the age of pending requests.
   The schedule is a polling interval, not a promised completion time.

## Rollout

The client requires the updated [rules](../firestore.rules) and the
[scheduled worker](../functions/index.js). Deploy the worker and rules to
the intended Firebase project before releasing the UI. Configure Cloud
Scheduler and the function's runtime identity with the required Auth,
Firestore and bucket list/delete permissions. The mobile app has no Admin credentials. Use a
Firebase project with [scheduled functions](https://firebase.google.com/docs/functions/schedule-functions) enabled. No live deployment is
part of local testing.

## Automated checks

Verified on 2026-12-21 with Flutter 3.47.6. Analysis reported no issues and
all 676 unit and widget tests passed. The 62 Firestore rules tests, the
worker integration test and the Android deletion scenario on
`Medium_Phone_API_37.0` passed with local emulators. The Android test uses
Flutter's test keyboard to enter credentials. Production scheduling and
physical-device input remain outside these automated checks.

Run from `TheCode/` with the pinned Flutter SDK, Node.js 22 or 24, Java 21+
and a disposable Android emulator. Run the commands sequentially as they
share emulator ports.

```powershell
npm ci --prefix test/firestore_rules
npm ci --prefix functions
flutter analyze --no-pub
flutter test test/features/shared/account_deletion
npm test --prefix test/firestore_rules
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-tarteeb-delete "npm --prefix functions test"
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/account_deletion_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

The Android test checks the real confirmation and password flow, the durable
request, the sign-out receipt and blocked return. The worker test uses a
different demo project and checks interrupted cleanup, nested data, another
owner and lock retirement. Neither test accepts live configuration.

## Manual verification scenario

1. Use disposable Auth and Firestore emulators. Create A and B with distinct
   data, including a Campus task, a Personal habit with a completion, an
   archived item and a reminder. Sign in as A.
2. Open deletion from Campus and cancel. Confirm A's data is unchanged and
   no request exists. Repeat from Personal. Verify that an unchecked box,
   blank password or incorrect password cannot create a request.
3. Submit with A's current password and explicit consent. Tap twice while
   waiting. Check for a single request under A's UID, sign-out and the queued
   status. Verify that A's saved alarms are gone and that B can still sign in.
4. Before the worker runs, attempt to sign in again as A. Check for the locked
   account message. Restart the app and confirm A cannot reopen the workspace.
5. In the disposable environment run the scheduled handler and check that A's
   Auth account, profile and every descendant are gone. Check B's records and
   sign-in again. Confirm the temporary lock is retired after its expiry.
