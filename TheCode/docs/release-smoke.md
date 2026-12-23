# Release smoke and triage · #102

## Android account and planning build · 24 December 2026

Built with `flutter build apk --release` using the default production flavor
and local production Firebase settings. Verified the v2 and v3 signatures
on `build/Tarteeb-Android.apk`, package `com.tarteeb.tarteeb`, version 0.1.0 (1),
70,060,244 bytes. SHA-256
`90651A188D6913B472E4A827C468FCC35FC67904C7CC3B0745D90043B732AEF4`.
The local test certificate is temporary. The team-signed release still
requires a separate review.

On Smoke102 (Android 17, API 37, x86_64, 720 × 1600 at 280 dpi), fresh
installation opened account creation and sign-in directly. Registered a
disposable account, saved Campus as default, confirmed an empty dashboard
and created a dated task in each mode. A cold launch restored Personal.
After sign-out and clearing only the test app's local storage, fresh sign-in
restored the same mode, both tasks and both dates. Verified completion of
the Campus task in Firestore while Personal remained open. The Personal
calendar showed the open task on its saved day and the Campus calendar
excluded the completed task. No application crash or ANR appeared in
Android exit history. The app submitted deletion from Preferences at
00:41:06 EET. With the PC worker disabled, Apps Script finished at 00:43:46.
Independent checks confirmed the Auth identity, profile and both tasks were
absent, no subcollections remained and the queue was empty. The two-hour
lock remains eligible for retirement from 02:43:44 EET.

These are targeted checks on a new APK. The earlier full checklist and
approval table below belong to the previous digest. File uploads are
deferred. Course links and notes remain enabled.

Flutter analysis reported no issues. All 972 unit and widget tests passed
after restoring the two fictional university schedule fixtures. The Dart
formatting check passed across 549 files.

## Decision

**All ten demo checks passed across two runs. Team sign-off pending.**
R01–R09 passed on the production APK. A fresh installation of the same
APK passed the targeted R10 retest with the Windows worker running.
A separate production backend test verified the subsequent migration to
Google Apps Script. The Windows task is disabled. No P0 or P1 remains open
for this demo configuration. Team signing and approval remain outstanding.

Run this checklist on a clean installation with one disposable test account.
Record each APK digest separately. Repeat after changing the APK or backend.

## Device and artifact matrix

| Date | Device | OS | Display | APK | Backend |
| --- | --- | --- | --- | --- | --- |
| 2026-12-23 | Smoke102 disposable Medium Phone AVD, x86_64 | Android 17, API 37 | 720 × 1600 at 280 dpi | Production release 0.1.0 (1) | Live production Firebase |
| 2026-12-23 | Same AVD, separate package | Android 17, API 37 | 720 × 1600 at 280 dpi | Development flavor, release mode 0.1.0-dev (1) | Local Auth and Firestore |

- Source revision `f4b83a816e36140c453e9e988787f0fea4be286c`, package
  `com.tarteeb.tarteeb`, minimum API 24, target API 36.
- Local test artifact `build/smoke102/Tarteeb-production-smoke.apk`, 70,060,250
  bytes, SHA-256 `BB80236437435523BBE7815E0439AB91366F1D218B3835F47769B1D2B5653D6B`.
- Temporary test certificate, v2 and v3 verified. Certificate SHA-256
  `D3563E522E22D99BB94C5DB0C6BD9E715A76366A64BDA5A0A140D9497D803913`.
  This APK is for local testing only. The team signing key was unavailable.
- Only one emulator and OS version were available. No physical phone was tested.
- The production retest ran from 02:11 to 02:17 EET on 23 December after a
  fresh install. The preflight output is in `build/smoke102/retest-preflight.txt`.

## Reproduce the run

From `TheCode`, use the [production configuration and signing setup](environments.md)
for the candidate. Let Flutter refresh generated plugin registration when
changing from integration tests to the release target.

```powershell
flutter build apk --release --flavor production --dart-define-from-file=config/production.firebase.local.json
./tool/verify_release_smoke.ps1 -Apk build/app/outputs/flutter-apk/app-production-release.apk -Device emulator-5560
```

Substitute the actual device serial and signed artifact path. The preflight
prints the signer fingerprint and APK digest, checks the package and debuggable
flag, refuses an existing package and launches the installed app. Compare
the signer against the team's expected certificate before approval. The
preflight does not submit credentials or clear device data.

## Fixed checklist

| ID | Action and pass condition | Production release |
| --- | --- | --- |
| R01 | Verify signature, package, version and digest. Fresh install and cold launch. | Pass. Temporary signature verified. Welcome opened without sample data. |
| R02 | Submit a blank form, register and select a default mode. | Pass. Both required fields rejected blanks. Campus opened and the profile stored the selection. |
| R03 | Sign out, sign back in and restart. | Pass. Cold start restored the session and Campus tasks opened. |
| R04 | Create, reopen, rename and complete a Campus task. | Pass. Essay became EssayFinal. Firestore confirmed completed status in Campus. |
| R05 | Switch to Personal, check isolation and create a dated task. Restart. | Pass. Personal was empty. Walk persisted with a deadline of 2026-12-23. |
| R06 | Open the Personal calendar on the due date. Check the inline item and mode. | Pass. The UTC day view for 23 December showed Walk as an all-day task deadline. |
| R07 | Create a daily habit, complete it, reopen and undo. | Pass. Read showed a one-day streak after reopening. Firestore confirmed the same date was incomplete after undo. |
| R08 | Grant permission, schedule a reminder and cancel it. Inspect Android alarms. | Pass. One alarm for 08:45 UTC, 15 minutes before 09:00. Android recorded cancellation and zero active alarms. Delivery at the scheduled time was outside this test. |
| R09 | Delete both tasks and restart. Inspect active lists and stored records. | Pass. Both lists were empty after restart. Both records had `archived=true`. |
| R10 | Delete the disposable account and verify automatic removal. Review Android exit history. | Pass on retest. The scheduled run removed the Auth user and all four Firestore records. No app crash or ANR observed. |

## Supplemental app checks

The production entry point requires live Firebase. A local-only entry point
in the ignored build directory initialized demo clients and passed them to
the same `createApp` root. The development package used release compilation,
the temporary certificate and ADB reverse forwarding on ports 9099 and 8085.
No production guard changed. The APK digest was
`DFD396514027815C63C3896142FA7A408A95C1A510DB719A224E6EEB9A3C97AD`.
These checks isolate app behavior and cannot approve the production APK.

| Rows | Observations on the isolated build |
| --- | --- |
| R01–R03 | Fresh install, registration, Campus selection, sign-out, sign-in and cold session restoration passed. |
| R04–R05 | Created Campus task Essay. A Google Play services package update stopped the process. After reopening, the task was present. Renamed it EssayFinal and marked it complete. The Personal list showed only Walk, due 2026-12-23. Both records had the expected modes in the emulator. |
| R06 | After restart, opened the Personal calendar day view. Walk appeared inline on 23 December as an all-day deadline in UTC. The deadline card has no separate detail route. |
| R07 | Created daily habit Read for 2026-12-23 UTC. Reopening showed one scheduled day in the streak. Undo changed the same stored completion from true to false. |
| R08 | Disabled preferences prevented scheduling. Enabled Notifications, granted Android permission and saved a reminder 15 minutes before 09:00 UTC. Android listed one pending alarm for 08:45 UTC. Removal recorded `alarm_cancelled` and left zero active alarms. Delivery at the scheduled time was outside this check. |
| R09 | Confirmed deletion of both tasks. Both stored records had `archived=true` and both active lists were empty after restart. |
| R10 | Stopped the disposable services without exporting data. No app crash or app ANR appeared in the checked Android exit history. This does not exercise the live deletion worker. |

## Defect log

### P1-03 · Production account deletion worker unavailable · Resolved for demo

1. Register a disposable account. Create a task and habit completion. Open
   **Preferences → Delete account**, reauthenticate, confirm and submit.
2. Expect sign-out, workspace lock and eventual removal of the identity,
   private files and Firestore subtree by the [scheduled worker](account-deletion.md).
3. The app signed out and displayed **Account deletion queued**. The request
   was confirmed and queued. Google Service Usage reported both Cloud Functions
   and Cloud Scheduler disabled. No worker was active during this first run.

**Initial manual cleanup.** After uninstalling the test APK, the smoke run removed only
the freshly created identity and its six verified records (profile, two tasks,
habit, completion and deletion receipt). No files were uploaded. The Firestore
commit checked each record's update time. A second check at 23:27 EET confirmed
the identity and all six records remained absent. No live credentials or
identifiers are included here.

**Remediation, 23 December 2026.** Verified an empty production queue and
zero Storage buckets. Installed the [Windows worker](account-deletion.md#windows-fallback)
on the demo PC with billing unchanged. This initial setup depended on
the PC staying awake, online and signed in with a valid Firebase CLI login.

All five [worker tests](../functions/test/process-deletions.test.js) and
the private course file integration test passed locally. Coverage includes
interrupted removal, storage failures, owner isolation, lock retirement
and sanitized errors.

**R10 retest, 23 December 2026, EET.** Fresh installation on Smoke102
passed preflight (`build/smoke102/worker-preflight.txt`). Verified the
new disposable profile, Campus task, Personal habit and nested completion
before submission. At 23:54:58 the app queued deletion and signed out.
The timer started the task at 23:56:36. Firestore recorded removal at
23:56:41. The task exited with code 0. Independent Auth and Firestore
lookups found no identity or records at the four saved paths. Zero requests
remained queued. No manual cleanup of backend data was needed.

The temporary lock held only `status: removed` and `retireAfter` under the
UID. It becomes eligible for cleanup at 01:56:40 EET on 24 December.
Retirement was verified in the emulator. Live expiry was not observed.

**Cloud migration, 24 December 2026, EET.** A separate backend test used
a fresh disposable production Auth identity. Seeded six owner-bound
Firestore documents with create-only writes, including two nested records
with missing parents. The client submitted a confirmed request using the
user's ID token at 00:11:46, after the PC run at 00:11:36.
The [Apps Script worker](account-deletion.md#google-apps-script) started
automatically at 00:13:42. Google recorded a completed time-driven run
lasting 7.219 seconds, with one removal and zero deferrals. At 00:13:49
the request became a two-hour lock, eligible for retirement at 02:13:44.
Independent reads found no Auth identity, none of the six documents, zero
subcollections and zero queued requests. The PC task was then disabled
before its next run. No billing change or APK update was required.

The 11 worker tests and one private file integration test passed locally.
Lock retirement was tested with simulated time. This migration check did
not repeat the Android UI steps or observe production lock expiry.

**Before wider rollout**, review the trigger creator's privileges and
monitor usage and queue age. A Storage bucket requires migration to a
worker with file support. Repeat R01–R10 on the team-signed APK and verify
lock retirement and any file cleanup on the target backend.

### P1-01 · Production Auth configuration · Resolved

1. On a clean install, tap **Create account**. Submit valid fictional test
   credentials, then retry once. Expect account setup and mode selection.
2. Open **Sign in** and submit the same credentials. Expect the service to
   evaluate the credentials.
3. Both flows initially showed generic failure text. The Firebase Android SDK
   returned `CONFIGURATION_NOT_FOUND` for `signUpPassword` at 01:48:57 and
   01:49:34 and `signInWithPassword` at 01:49:59 EET. No account ID or
   session was issued. The production app ID, project, package and key matched
   the local Android SDK configuration. No credentials appear in this report.

The production [Auth configuration API](https://cloud.google.com/identity-platform/docs/reference/rest/v2/projects/getConfig)
returned HTTP 404. After switching to an authorized Google account, initialized
Firebase Authentication and enabled only email/password sign-in. The API
confirmed passwords are required. The same production APK passed R02–R03.

### P1-02 · Production Firestore denied all clients · Resolved

Reading the active `cloud.firestore` release showed a catch-all denial,
including authenticated owners. With project approval, deployed only
the [reviewed Firestore rules](firestore-security.md#privacy-audit) to
`tarteeb-402-prod` at 2026-12-22 23:58:01 UTC. Read the active rules back
and verified a match against the tested revision after normalizing line
endings and surrounding whitespace. No indexes, Storage rules or Functions
were deployed. R02–R09 verified live profile, task, calendar and habit access.

### Build-01 · Stale plugin registration · Resolved locally

After integration tests, building the production release with `--no-pub`
failed at `compileProductionReleaseJavaWithJavac`. Generated registration
still referenced `IntegrationTestPlugin`. The command above refreshed the
generated files, compiled successfully and produced the installed APK.
No generated source edits were required.

### Environment observation

Android System UI stopped responding during the first emulator boot while
Gradle ran, before APK installation. Restarting the disposable device after
the build restored normal operation. Android attributed the later interruption
during the isolated R04 run to a package update, with no app crash trace.

## Triage and approval

P0 covers data loss, data exposure or a launch failure. P1 blocks a required
flow without a practical user workaround. P2 has a workaround and P3 is cosmetic.
Record reproduction steps, expected and observed behavior, scope and retest
for each issue. Block approval for any open P0/P1 or unverified required row.

| Reviewer | Tested SHA-256 | Decision | Date |
| --- | --- | --- | --- |
| Team reviewer | — | Pending | — |
