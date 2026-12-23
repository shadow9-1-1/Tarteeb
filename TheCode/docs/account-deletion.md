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
   worker checks for due work every five minutes. Apps Script handles up to
   five requests per pass and Node up to 20. Each uses a conditional write and a 15-minute
   retry delay. The request document ID is the only source of the UID.
3. The worker deletes that Firebase Authentication identity and recursively
   deletes `users/{uid}`. Only the Cloud Function supports [course files](course-files.md)
   and removes them under the exact `courseFiles/{uid}/` prefix. The other
   workers require zero Storage buckets. Firestore cleanup covers the profile, tasks, courses, meetings,
   calendar events, focus sessions, habits and nested completions. The operation
   includes archived documents and descendants with missing parents. A missing
   Auth user is safe on retry. Partially removed trees remain blocked and queued.
   Node workers use [Firestore recursive deletion](https://googleapis.dev/nodejs/firestore/latest/Firestore.html#recursiveDelete).
4. Only after all removals succeed does the worker replace the request with
   `status: removed` and a retirement timestamp. This lock lasts two hours to
   cover [previously issued ID tokens](https://firebase.google.com/docs/auth/admin/manage-sessions).
   A subsequent run removes expired locks.
   Operators should monitor scheduler failures and the age of pending requests.
   Completion time depends on availability, retries and queue size.

## Rollout

The client requires the updated [rules](../firestore.rules) and one active
worker. Every worker processes **all confirmed, due requests**. Review
the queue before enabling a worker. The app holds no Admin credentials.

### Google Apps Script

**Active as of 24 December 2026.** One time-driven trigger runs
`processQueue`. The PC task is disabled after a successful
[live migration test](release-smoke.md#defect-log). Billing stayed unchanged.

The private standalone [worker](../apps-script/Code.gs) runs on Google's
servers. Keep the project private. Anyone who can edit the code can change
what the trigger runs with the creator's permissions. The
[manifest](../apps-script/appsscript.json) requests Datastore, Identity
Toolkit, read-only Cloud Storage, external requests and trigger management.
These OAuth grants follow the creator's access across projects. The code
fixes the target to `tarteeb-402-prod`. No service account key or password
is stored. No web app deployment is needed.

1. For a new installation, create a private standalone Apps Script project,
   enable manifest visibility in Project Settings and copy both source files.
   For updates use the existing project. Saved changes affect the next run.
2. Run `preflight` and review the permission screen. This checks Auth lookup,
   Firestore queries, collection discovery and an empty Storage inventory.
   Review outstanding requests before enabling processing.
3. Run `installSchedule` once. It refuses existing triggers and due requests.
   In Triggers, verify one [five-minute timer](https://developers.google.com/apps-script/reference/script/clock-trigger-builder#everyMinutes(Integer))
   for `processQueue`. The trigger runs as its creator, even with their PC off.
4. Check **Executions** for successful time-driven runs and the aggregate
   removed, retired and deferred counts. Verify a disposable account end to
   end before switching over. A successful empty poll alone is insufficient.

The worker handles up to five due requests per pass. A conditional write
claims each request, so an overlapping PC run cannot claim the same version.
The worker checks Storage around removal, deletes the Auth identity, lists
the user's subcollections and pages through [recursive document lists](https://firebase.google.com/docs/firestore/reference/rest/v1/projects.databases.documents/list).
It verifies no collections remain, then deletes the profile and replaces
the request with a temporary lock in one conditional commit.

Monitor [Apps Script quotas](https://developers.google.com/apps-script/guides/services/quotas)
and [Firestore free usage](https://firebase.google.com/docs/firestore/pricing#free-quota).
Quota exhaustion, missing access or adding a Storage bucket can delay cleanup.
Review failed executions and run `preflight` after restoring access.
For rollback, remove the cloud trigger, wait for any active execution to
finish, then enable the existing PC task below. Leave requests and locks in
place for retries.

### Windows fallback

The existing task is disabled. Use it only for rollback after stopping the
Apps Script trigger. Check `(Get-ScheduledTask -TaskName $task).State` to
verify whether it is enabled.

The [desktop worker](../functions/desktop-worker.js) targets only
`tarteeb-402-prod`. Use it while the project has **zero Storage buckets**.
It checks the [bucket inventory](https://cloud.google.com/storage/docs/json_api/v1/buckets/list)
before claiming a request and again after Auth removal. A failed, paginated
or nonempty listing stops cleanup and leaves the request queued. Auth may
already be gone on retry. Firestore supplies the time for expiry and leases.

Keep the PC awake, online and signed in to Windows. The task runs under the
installing user's interactive session and uses the Firebase CLI's active
global login. It needs permission to list buckets, delete Auth users and
read, write and recursively delete the relevant Firestore data. Check the
login after switching accounts. The task stores no credential. This setup
depends on a person's access and availability and is suitable for the demo.

From `TheCode` with Node 22 or 24 and the intended Firebase CLI login, run
the read-only check first. The [installer](../tool/install_deletion_worker.ps1)
requires an empty queue and refuses an existing task. Use `-Enable` only
for an initial installation or after removing the previous registration.

```powershell
npm ci --prefix test/firestore_rules --ignore-scripts
npm ci --prefix functions --ignore-scripts
./tool/install_deletion_worker.ps1
./tool/install_deletion_worker.ps1 -Enable
```

The task runs a pinned copy in `%LOCALAPPDATA%\Tarteeb\DeletionWorker`.
Editing the checkout does not update that copy. Verify a recent successful
run (result 0), the next run time and queue age before each demo. For a
failure, check CLI access, connectivity and inventory. The standalone
`--check` reads the queue count and inventory without processing requests.

```powershell
$task = 'Tarteeb - Production account deletion'
Get-ScheduledTaskInfo -TaskName $task
node functions/desktop-worker.js --check
```

To pause, run `Disable-ScheduledTask -TaskName $task` and allow any active
pass to finish. Resume with `Enable-ScheduledTask -TaskName $task`. To
retire the paused task, run `Unregister-ScheduledTask -TaskName $task`.
Removing the registration leaves the queue and local snapshot in place.

### Hosted worker

Before enabling file uploads, stop any Apps Script or Windows schedule
and deploy [removeQueuedAccounts](../functions/index.js)
with [scheduled functions](https://firebase.google.com/docs/functions/schedule-functions)
and the configured private course bucket. Grant the runtime identity only
the required Auth, Firestore and bucket list/delete permissions. Verify
private file cleanup, nested documents and lock retirement before rollout.

## Automated checks

Run `node --test functions/test/apps-script.test.js` to exercise the Apps
Script source locally with simulated Google API responses. The complete
worker suite below also exercises the Node workers against emulators.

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
