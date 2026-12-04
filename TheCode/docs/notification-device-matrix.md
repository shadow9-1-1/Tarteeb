# Android notification permission and schedule lifecycle

The acceptance gate is that denying notifications never prevents task creation,
editing, completion, deletion, or mode navigation. Reminder failures must stay
inline and leave the task saved. A denied reminder retains its local intent so
granting permission and returning to the app can reconcile it.

## Repeatable native checks

Start a disposable Android emulator, then run from `TheCode/`:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tool/verify_notifications.ps1 -Device emulator-5554
flutter test test/features/shared/reminders --reporter expanded
```

The runner builds the Firebase-disabled development app, clears its app data,
and executes `integration_test/notification_lifecycle_test.dart` in **denied**
and **granted** OS states. API 33+ uses `POST_NOTIFICATIONS`; earlier versions
use the app notification app-op. It fails if the plugin observes a different
permission state. It sets `user-fixed` for automated denial so an OS dialog
does not block the runner; this does **not** test tapping the permission dialog.
The runner accepts emulator serials only and clears development app data and
test alarms at the end, including after a failed test. Do not use this package
for another concurrent test/manual session. It never contacts Firebase.

The native tests use real notification/plugin calls and device preference
storage with local task/navigation fixtures. They verify:

- Create a dated task, save/edit/remove a reminder, edit its source due date,
  complete/reopen/delete the task, create another task, and navigate modes.
- The granted case has exactly one native pending request after an edit, using
  the same ID and the expected UTC fire time. The denied case has none and shows
  the explanation. Both cases preserve successful task mutations.
- Past and exactly-now reminder saves preserve the previous valid intent/alarm.
- Date-only reminders move from 09:00 UTC to 09:00 Africa/Cairo (07:00 UTC in
  the fixture), retaining the date and ID across controller/repository recreation.
- A saved reminder whose time passes is cancelled and remains editable. Moving
  its account timezone back to a future fire time reschedules only that ID.
- Deleting the reminder clears the journal and cannot rearm it on refresh.

Dates and IDs are fixed; native deadlines are in January 2035 and the injected
controller clock advances to test expiry. This tests scheduling and cancellation,
not wall-clock notification arrival. The focused unit/widget suite additionally
covers permission revocation/recovery, granting after a denied timezone edit,
absolute-time invariance, DST-gap rejection, cancellation failures and layouts.

## Manual device matrix

Record the build commit, device/OEM, API level, target SDK, account timezone,
device timezone, battery mode, actual observation and evidence for each run.
Use a fictional local/demo task or an isolated Firebase test account. Never
interpret an automated pending-request check as observed background delivery.

The pinned Flutter configuration sets **minSdk 24, targetSdk 36**. The manual
matrix samples notification behavior boundaries; a passed row covers only that
device/API, not every OEM or intervening Android release.

| Device/API sample | Permission behavior to exercise | Manual status |
| --- | --- | --- |
| Android 7, API 24/25 (minimum) | No runtime notification prompt; system app notifications on/off | Not run: device/image unavailable |
| Android 8, API 26 | App notifications and the Planning reminders channel independently on/off | Not run: device/image unavailable |
| Android 12L, API 32 | Pre-runtime-permission behavior; background/inexact alarm delivery | Not run: device/image unavailable |
| Android 13, API 33 | Fresh install: Allow, Don't allow, dismiss; subsequent denial and Settings recovery | Not run: device/image unavailable |
| Android 16, API 36 (target) | Runtime permission, channel settings, resume after revocation, battery restrictions | Not run: device/image unavailable |
| Available emulator, API 37 | Runtime permission, app usability and native scheduling | Automated results recorded below; manual dialog/delivery checks pending |

For each available row, execute these scenarios and record Pass/Fail/Blocked;
leave an unexecuted scenario marked **Not run**.

| ID | Steps | Expected observation |
| --- | --- | --- |
| N01 | Clean install; create/edit a dated task before enabling Notifications in Preferences | No unsolicited OS prompt; task saves and navigation works |
| N02 | Enable app preference; save a future reminder; select Don't allow (API 33+) or block app notifications in system settings (older APIs) | Inline denial, no pending request; task remains saved; create/edit/complete/delete another task and switch modes successfully |
| N03 | Fresh API 33+ state; save reminder and dismiss dialog without selecting | Permission stays ungranted; app remains usable; no claim that delivery is scheduled |
| N04 | Fresh state; select Allow on explicit Save | One future request, Scheduled feedback; no duplicate after Retry/resume |
| N05 | Deny again, then grant through Android app notification settings; return to Tarteeb | No prompt loop on resume; eligible saved intent schedules once without losing task data |
| N06 | With a pending alarm, revoke OS permission in Settings; return to Tarteeb; edit/remove reminder | Foreground reconciliation cancels the alarm; denial stays inline; task/reminder controls remain usable |
| N07 | Create a future reminder, change lead time, then edit the source date/time | Same reminder ID, one replacement request at the new time; no delivery at the superseded time |
| N08 | Remove reminder, then separately complete/delete its source task | Pending request and local intent disappear; relaunch/resume cannot recreate removed reminders |
| N09 | Save a past or exactly-now reminder, including an invalid edit of an existing future one | Validation shown; no permission prompt or immediate notification; prior valid schedule remains intact |
| N10 | Let a saved reminder expire, then resume | It is not scheduled again; expired feedback lets the user edit/remove it |
| N11 | Date-only task: set 09:00; change account zone UTC → Africa/Cairo and back | Date stays fixed; UTC instant shifts with account zone; only one alarm; a now-past instant is cancelled |
| N12 | Timed task/event: change account zone; separately change the Android device zone and resume | Existing absolute UTC instant stays fixed. A device-only zone change does not replace the chosen account zone |
| N13 | Account zone America/New_York; try 02:30 on 2027-03-14 (DST gap) | Inline nonexistent-time validation; old valid alarm is preserved; no silent time normalization |
| N14 | Enable permission and channel; background app with a reminder a few minutes ahead; repeat in foreground | Observe one generic notification; record actual delay, app state and battery restrictions |
| N15 | Disable only Planning reminders channel, then re-enable it | Record channel suppression separately from app permission. A stored pending request alone does not prove visible delivery |
| N16 | Schedule future reminder, restart app, then normally reboot device | Future alarm is retained/reconciled; record observed delivery. Do not use force-stop as a reboot substitute |

Android permits an inexact alarm to be delayed; do not use a strict seconds-level
deadline for N14. Keep the observation open until delivery or document a bounded
timeout and device restrictions. A force-stopped app is a separate scenario.

### Reset the runtime prompt for a manual API 33+ run

With the development app installed on the selected test emulator:

```powershell
adb -s emulator-5554 shell pm revoke com.tarteeb.tarteeb.dev android.permission.POST_NOTIFICATIONS
adb -s emulator-5554 shell pm clear-permission-flags com.tarteeb.tarteeb.dev android.permission.POST_NOTIFICATIONS user-set
adb -s emulator-5554 shell pm clear-permission-flags com.tarteeb.tarteeb.dev android.permission.POST_NOTIFICATIONS user-fixed
```

Launch the **normal** development app for manual tests; the automated runner
sets permission itself. To observe actual arrival, choose a real near-future
deadline instead of the automated 2035 fixtures. Inspect the native alarm queue
with `adb -s emulator-5554 shell dumpsys alarm` and filter for
`com.tarteeb.tarteeb.dev`, but still observe the notification shade for N14.

References: [Android notification permission and test reset commands](https://developer.android.com/develop/ui/views/notifications/notification-permission),
[inexact alarms and delivery constraints](https://developer.android.com/develop/background-work/services/alarms/schedule).

## Execution record

Run date: 2026-12-04, Africa/Cairo. Available device: `Medium_Phone_API_37.0`,
`emulator-5554`, Android 17/API 37. The complete runner exited with code 0 and
cleared its fixture app data/alarms.

| Check | Observed result |
| --- | --- |
| OS permission denied: task UI lifecycle and navigation | Passed |
| OS permission denied: past saves, timezone changes, journal recreation | Passed; no pending requests |
| OS permission granted: task UI lifecycle and navigation | Passed; edit replaces the same alarm ID; remove/complete/delete cancel |
| OS permission granted: past saves, timezone changes, journal recreation | Passed; expected UTC times, expiry cancellation and rescheduling |
| Focused reminder unit/widget suite | 18 tests passed |
| Static analysis of the new native test | No issues |
| Dart formatting and diff whitespace | Passed |

The two denied tests took 23 seconds and the two granted tests 22 seconds,
excluding build/install. **App usability with permission denied passed on this
emulator.** No physical device, older Android image, permission-dialog tap or
observed notification arrival is implied by this record; those manual matrix
rows remain unverified.
