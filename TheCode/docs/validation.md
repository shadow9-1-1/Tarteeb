# FR-S10 — Required fields, dates and times

Task create/edit forms in both modes validate input before submitting a write.
The existing Firestore schema already has optional `startsAt` / `endsAt` fields;
the shared task editor now exposes that interval so invalid times can be explained
and corrected inline. No new collection or schema migration is required.

## Behavior

- Titles must contain non-whitespace text and remain within the existing
  160-character limit. Notes retain their 10000-character limit.
- Dates use real calendar days in YYYY-MM-DD format, including leap-year checks.
  Times use 24-hour HH:mm, from 00:00 through 23:59. Invalid values are rejected,
  never rolled into another date or time. Surrounding form whitespace is trimmed.
- Due dates are optional; past dates are allowed. All four interval fields can be
  blank. Entering any interval component requires both dates and both times.
- End must be strictly later than start. Equal endpoints and reversed intervals
  cannot be saved. Overnight intervals are valid when the end date is later.
- Interval entry uses the device's local time zone, stated above the inputs.
  Saved endpoints are UTC instants and display locally after reading. Local times
  normalized by the device clock, such as a daylight-saving gap, are rejected.
  New ambiguous local times use the platform's offset choice; explicit offset
  selection and recurring schedules are outside this feature.
- Unchanged stored intervals preserve exact timestamps, including seconds and
  repeated local times. Editing other task fields never rounds an interval.
  Clearing all four fields removes it.
- Validation messages wrap beneath their fields. Each error has a live-region
  semantic label containing the field name and explanation. Save focuses and
  scrolls to the first invalid field. After a failed submit, changing an endpoint
  revalidates the dependent fields without another save attempt.
- Invalid drafts remain editable without a repository call or success feedback.
  Existing busy, duplicate-submit protection, discard confirmation and network
  failure states remain in place.

## Implementation and persistence

`core/domain/field_validation.dart` supplies strict date/time and interval checks.
`TaskEditorViewModel` produces an immutable `TaskValidationState` with ordered
field errors and typed interval endpoints. The reusable `AppIntervalFields`
uses `AppTextField` for accessible labels and error announcements.

Task actions validate before invoking persistence. The in-memory repository and
planning document constructors also reject invalid required fields and intervals,
so bypassing the form cannot save them. Shared planning date/interval validation
applies to task, calendar and focus documents; meeting ranges keep their existing
strict minute/date constraints. The Firestore rules remain an independent server
boundary and continue enforcing the schema and authenticated owner.

Firebase task reads and writes stay under `users/{uid}/tasks` with explicit mode
filtering. Valid intervals survive navigation and app recreation; invalid updates
leave the saved record unchanged. The offline demo remains session-only.

## Automated verification

From `TheCode/`:

```sh
flutter analyze
flutter test test/features/shared/tasks test/app/task_validation_test.dart test/app/task_flow_test.dart test/features/shared/planning/data/document_codec_test.dart test/core/widgets/app_widgets_test.dart
```

Tests cover blank/whitespace titles, leap dates, malformed times, partial pairs,
equal/reversed/overnight intervals, exact timestamp preservation, repository write
rejection, inline live-region semantics, first-error focus, correction, removal
and both modes. Existing task layout tests exercise narrow displays, 3x text,
light/dark themes, pending writes and cancellation.

Start the local Firebase and Android emulators, then run the shared persistence
scenario (it refuses live Firebase projects):

```sh
test/firestore_rules/node_modules/.bin/firebase emulators:start --only auth,firestore --project demo-tarteeb
flutter test integration_test/dashboard_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json
```

The FR-S07/S08/S10 scenario submits invalid titles and reversed intervals through
the UI, verifies no record was created, then saves a corrected interval. It
recreates the app, checks persisted endpoints, rejects invalid direct repository
updates and verifies unrelated edits retain the endpoints. It also exercises
mode separation and account isolation.

Verified on 2026-12-01: `flutter analyze` reported no issues. The full unit/widget
run passed 284 tests and exposed one existing interaction test that needed to
scroll to Save in the longer form. After updating that interaction, its complete
four-test file passed, covering all 285 suite cases across the full run and
focused rerun. The Android/Firebase integration scenario passed against local
Auth and Firestore emulators. Formatting and `git diff --check` passed.

## Manual verification scenario

1. Sign in to an emulator account and open **Campus → Tasks → New task**. Submit
   an empty or whitespace-only title. Verify the inline explanation, focus on
   the title, and no new task or success message.
2. Enter a valid title and due date `2026-02-30`. Submit, confirm the date error,
   then correct it to `2024-02-29`. The past date must be accepted.
3. Enter only Start date. Submit and check that each missing date/time field
   explains what is needed. Try `24:00`, `12:60`, and an invalid end date.
4. Set both dates to `2026-12-01`, Start time to `10:00`, End time to `09:00`.
   Submit, then try `10:00` for the end. Both must be rejected. Change the start
   to `08:00`; the end error clears. Save and verify the interval in details.
5. Reopen the editor, change the title only, and save. Relaunch and verify both
   endpoints persist. Set the start to `2026-12-01 23:30` and end to
   `2026-12-02 00:30`; the overnight interval saves. Clear all four fields and
   save; the interval is removed. Partial clearing is rejected.
6. Repeat in Personal. Verify records remain in their own mode. Sign in as
   another account and confirm the first account's records remain private.
7. Enable TalkBack/VoiceOver and navigate invalid fields: each error should
   announce the field name and explanation. Repeat on a narrow screen with 3x
   text and both themes; messages wrap and the invalid field remains reachable
   above the keyboard. Cancel a dirty invalid form and verify discard handling.

The manual scenario is supplied for interactive verification; automated semantic
assertions do not replace listening to an actual screen reader.
