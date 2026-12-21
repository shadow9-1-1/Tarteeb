# FR-C10: Campus deadline and class reminders

Open **Campus reminders** from Campus tasks, the dashboard, or a course detail
page. The screen lists upcoming assignment deadlines, exams/course events, and
class occurrences in a selectable week. Course details also expose reminder
controls beside eligible assignments and upcoming events. The route is guarded
by authentication and exists only in Campus. The demo explains that a signed-in
workspace is required.

Enable Notifications in account Preferences, choose a lead time and select Save
reminder. Date-only assignments also offer a time on the due date, interpreted
in the account time zone. Update reminder replaces the timing under the same
alarm ID; Remove reminder cancels it. Each class reminder applies to one selected
occurrence, identified by meeting ID and its date in the meeting's own time zone.

## Sources and ownership

This feature reuses the existing academic records and local reminder journal:

- Assignments are Campus `TaskDocument` records linked by `courseId`.
- [Exams](course-exams.md) are timed `CalendarDocument` records with `sourceType: course` and a stable
  `sourceId`. Other course events use the same reminder path. Titles are never
  inspected to guess whether an event is an exam.
- Classes use `MeetingDocument` recurrence rules. Explicit linked calendar blocks
  use their own stable event IDs and the existing calendar deduplication rules.

The screen reuses the owner-bound Campus calendar snapshot query, which filters
Firestore collections to the authenticated owner, Campus mode and non-archived
records. No new Firestore collection, schema field, index or rule is needed.
Class and exam source authoring remains outside FR-C10; this change provides
reminder controls for their existing model records, not new source editors.
Typed examples that seed both sources are in
`integration_test/campus_reminders_test.dart`.

Reminder intent is stored in device preferences, partitioned by owner and build
environment. Native pending requests use installation-allocated alarm IDs.
Reloading the app restores the same intent and ID. Reminders do not sync to a
second device. The selected class week defaults to the current week on a fresh
visit; changing it does not change already saved occurrence reminders.

## Reconciliation and states

Acknowledged task/planning mutations notify the existing reminder lifecycle.
Previous alarms are cancelled before source reload, then valid updated times
are scheduled under the same IDs. A failed reload retains retryable intent but
does not leave the old mode's alarms active. Deletion/archival, assignment
completion, missing sources, or course archival remove the associated alarms.
Historical assignments remain viewable after course archival. A weekday or
validity edit that removes the selected class occurrence cancels its reminder;
it does not silently select a different date.

The screen separates loading, sanitized read errors with Retry, and empty source
sections. It excludes completed, archived, unlinked and past sources; today's
date-only assignments remain available, with save-time validation rejecting a
past reminder time. The existing calendar can display past occurrences and their
expired reminder controls. Saving requests OS permission only after explicit
user action. Denial retains intent and explains how to enable notifications;
source creation/editing still succeeds. Pending operations disable duplicate
actions. Unsupported platforms explain the limitation without reporting a
successful schedule. Controls wrap and scroll at large text sizes.

Startup, foreground return, Refresh, account/notification/time-zone changes and
acknowledged source writes reconcile alarms. Sign-out cancels native alarms;
other accounts cannot read the previous owner's reminder intent. Remote edits
are reconciled when this device next loads sources while connected; a closed
local app cannot observe another device's offline changes.

Android retains the existing `inexactAllowWhileIdle` scheduling mode. OS power
management may delay delivery. The implementation does not request exact-alarm
permission or promise exact-time delivery. See [shared reminders](reminders.md)
for platform setup, reboot behavior, retry semantics and notification privacy.

## Automated verification

Verified on 2026-12-04: all 439 unit/widget tests passed, and the Android FR-C10
integration scenario passed with local Auth/Firestore emulators and real native
pending notification requests. Static analysis, formatting and whitespace checks
also passed. Manual delivery observation and iOS execution were not performed.

Run Flutter builds/tests sequentially from `TheCode`:

```powershell
flutter analyze
flutter test
```

For the native scenario, start an Android development emulator. Grant permission
to the installed development build (or grant during the test's permission wait
after its first install), then run:

```powershell
adb -s emulator-5554 shell pm grant com.tarteeb.tarteeb.dev android.permission.POST_NOTIFICATIONS
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/campus_reminders_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

The native test uses actual Firebase Auth/Firestore emulators, the app's production
composition, device preferences and the notification plugin. It saves all three
reminder types through the UI, edits their sources through acknowledged planning
mutations, checks native pending request IDs and timestamps, recreates the app,
archives each source and verifies cancellation, then verifies sign-out cancellation.
This verifies native scheduling, not human-observed background delivery.

## Manual verification scenario

1. Use local Auth/Firestore emulators on Android or iOS and sign in. Create a
   course and future assignment. Seed a future course-linked exam calendar record
   and weekly meeting for the same owner/course using the typed examples above.
2. Leave Notifications disabled. Open Campus reminders and try Save reminder.
   Confirm explanatory feedback, no alarm, and no impact on the source records.
3. Enable Notifications in Preferences. Save an assignment reminder but deny OS
   permission. Confirm the intent remains, the permission message is visible,
   and no alarm is pending. Enable OS permission and retry/update.
4. Save a reminder for the exam and a selected class occurrence. Confirm Scheduled
   on this device. Choose another class week; existing reminders must not move to
   another occurrence. Check matching controls in the course detail and calendar.
5. For a reminder a few minutes in the future, background the app and observe one
   notification, allowing for OS scheduling delays. Check foreground behavior too.
6. Edit the assignment due date, exam time and class start time through an
   acknowledged planning mutation (or its source editor when available). Confirm
   only the new times remain pending. Archive/delete each source and confirm its
   alert is cancelled. Repeat with course archival and assignment completion.
7. Save again and restart the app. Confirm intent and IDs survive. Change account
   time zone and verify date-only reminders move while the due date stays fixed.
   Sign out and confirm alarms cancel; another account must not expose them.
8. Stop Firestore and refresh to test Retry; test a source update followed by failed
   reload, then recover. Repeat save/update/remove at 320px with large text in light
   and dark themes. Verify pending saves cannot produce duplicate alarms.

The manual scenario is provided for device verification. iOS execution and actual
foreground/background delivery require separate device observation.
