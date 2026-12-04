# FR-S13 — Local task and event reminders

Enable **Notifications** in account Preferences, then open a dated task or a
calendar entry. Choose **Remind me** (at the event, 5/15/60 minutes or one day
before), optionally choose the time on a date-only deadline, and select **Save
reminder**. **Update reminder** replaces its timing; **Remove reminder** cancels
it. Android/iOS permission is requested only by that explicit save action.
Denied permission produces inline feedback and retains a retryable reminder
intent. Task creation and editing use their normal persistence path regardless
of permission, platform support or notification failures.

Calendar reminders support tasks, explicit blocks and individual meeting/habit
occurrences. A recurrence occurrence keeps its source-local calendar date so
changing its time reschedules that occurrence. Selecting one occurrence does
not opt into all future occurrences. Undated tasks and completed/archived or
missing sources cannot acquire reminders. Dates/times resolve using the same
eligibility rules as FR-S12. Date-only reminders default to 09:00 in the account
timezone without changing the saved deadline. Nonexistent DST wall times and
past reminder times receive inline validation. At most 60 reminder intents per
account are stored on a device, below iOS's pending-request limit.

## Persistence and reconciliation

`ReminderController` serializes device operations and exposes busy, scheduled,
denied, disabled, expired, unsupported and failed states. `ReminderRepository`
persists a versioned journal in device preferences, partitioned by owner and
build environment. IDs are allocated monotonically across owners within that
installation, avoiding hash collisions. Reminder preferences are device-local;
they do not sync to another phone. Source tasks/events continue to use their
existing owner-scoped repositories. No Firestore schema/rule change is needed.

Edits retain the alarm ID. The desired intent is persisted, the previous alarm
is cancelled, and the replacement is scheduled. Removal first persists a
tombstone, then cancels and removes the preference. Interrupted/failed operations
remain recoverable by **Retry reminders** or foreground reconciliation. Pending
request fingerprints prevent unnecessary re-scheduling of unchanged alarms.

After an acknowledged task or planning mutation, previous alarms for that mode
are cancelled before reloading sources. A reload failure cannot leave the old
mode alarms active; retry reconciles the latest records. Completion, deletion,
archival or lost eligibility removes the reminder. Reopening does not silently
restore a removed reminder; save a new one if desired.

Startup, foreground resume, account changes, timezone changes and notification
preference changes reconcile device alarms. Disabling Notifications cancels
alarms while retaining the user's intent. Permission revocation is checked on
resume/retry. Sign-out cancels pending/displayed app notifications; another
account cannot read or act on the prior owner's preferences. Late operations
are guarded by a session generation and any late scheduled alarm is cancelled.
Notification text is deliberately generic so a locked screen or an uncertain
cancellation cannot reveal a task title or account information.

Remote source edits are observed when this device next refreshes/reconciles
while connected. Local alarms cannot learn about another device's edit while
this app remains closed. Offline source-read failures surface safe feedback;
they are not interpreted as deleted records.

## Platform setup and limits

The pinned `flutter_local_notifications` 22.0.1 package matches this project's
Android SDK/Gradle setup. Android includes notification/boot permissions,
scheduled/boot receivers, Java desugaring and a retained monochrome icon. iOS
initialization suppresses automatic permission prompts and sets the notification
center delegate. See the [versioned package setup](https://pub.dev/packages/flutter_local_notifications/versions/22.0.1).

Android uses **inexactAllowWhileIdle**, so no exact-alarm permission is requested.
Power management and OS policy can delay delivery. Boot/package-replacement
receivers restore the OS's saved alarms after a normal reboot/update. Force-stop,
OEM battery restrictions, notification-channel settings and OS permission can
prevent delivery. iOS pending alarms are managed by the system. Web and desktop
show an unsupported explanation; they do not pretend to schedule alarms.
No notification permission is requested during onboarding or task creation.

## Automated verification

For the granted/denied native runner, lifecycle acceptance checks and the
version-by-version manual checklist, see the
[Android notification device matrix](notification-device-matrix.md).

Verified on 2026-12-03: the 325-test full unit/widget run passed. After the final
short-viewport error-banner adjustment, all 15 focused reminder tests passed.
The final Android native alarm integration passed, static analysis reported no
issues, and formatting/diff whitespace checks passed. iOS execution and observed
background delivery remain part of the manual scenario below.

Run from `TheCode/`, sequentially:

```sh
flutter analyze
flutter test
```

Focused tests are in `test/features/shared/reminders/`. They exercise replacement
order and stable IDs, deletion, task edits/completion, failed reloads, permission
denial with successful task creation, retryable cancellation/scheduling errors,
owner changes during pending work, persistence across repository/controller
recreation, timezone changes, DST validation and normal/large-text UI feedback.

Native Android integration is `integration_test/reminders_test.dart`. Use a
development emulator with POST_NOTIFICATIONS granted. For a previously installed
development build containing this permission:

```sh
adb -s emulator-5554 shell pm grant com.tarteeb.tarteeb.dev android.permission.POST_NOTIFICATIONS
flutter test integration_test/reminders_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/development.json
```

On the first install, grant after the test's `waiting for emulator
POST_NOTIFICATIONS permission` message. The test waits up to 90 seconds for the
grant. It uses fictional local source fixtures, actual device preferences and
the native notification plugin; it does not contact Firebase or live accounts.
It checks pending alarms after edit/removal, task completion/deletion, event
change/deletion, controller recreation and sign-out. This verifies native
scheduling/cancellation, not a human-observed notification arriving on time.

## Manual verification scenario

1. Sign in as A on Android or iOS. Leave Notifications disabled and create a
   dated task. Verify creation succeeds without a permission prompt.
2. Enable Notifications in Preferences. Open the task, choose a reminder a few
   minutes ahead, and Save. Deny OS permission. Verify explanatory inline
   feedback, no scheduled alarm, and that creating another task still succeeds.
3. Grant permission in device settings and return/retry. Verify the saved
   reminder becomes Scheduled. Background the app and observe delivery, allowing
   for the platform's inexact timing. Check foreground delivery separately.
4. Schedule a new future reminder. Change its lead time and verify the previous
   time does not also notify. Remove it and verify no notification arrives.
5. Schedule again, then edit the source deadline/start time. Verify only the new
   time is pending. Complete or delete the task; verify its alarm is cancelled.
   Repeat with a calendar block using an emulator planning fixture.
6. For a date-only deadline, select a time and change the account timezone.
   Verify the due date stays fixed while the device alarm uses the new zone.
   Try a past time and a DST gap to check accessible inline validation.
7. Restart the app, then reboot the device. Verify future alarms remain pending.
   Disable Notifications or revoke permission, resume, and verify cancellation.
8. Sign out of A with a future alarm pending. Sign in as B and verify no A alarm
   or reminder intent appears. Return to A and verify eligible saved intents
   reconcile. Check retry after offline/platform failure and narrow/large-text
   layouts with a screen reader.

This manual scenario is supplied for device verification. iOS builds, manual
screen-reader listening and real-device background delivery require their
respective target devices and are not implied by Android automated checks.
