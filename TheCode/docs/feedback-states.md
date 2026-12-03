# FR-S19: loading, empty, success, validation and network feedback

Task lists, calendars and dashboards use `RepositoryStateView`. Initial reads,
refreshes and retries explicitly show loading. A failed read never becomes an
empty list or a stale successful result. Errors use safe, actionable messages;
only retryable reads offer Retry. Calendar/dashboard empty states remain inside
their content so date navigation and counts remain available.

Task forms preserve their draft after a rejected or unconfirmed save. Required
fields and invalid dates/intervals show inline accessible errors and focus the
first invalid field. Pending writes disable repeat submission; only an
acknowledged write triggers confirmation and reloads the relevant mode.
Valid submission releases field focus so a failed save cannot reopen the native
keyboard and scroll away from the error and retry action.

Task confirmations are dismissible live-region banners within the originating
mode. They survive navigation in that mode until dismissed or another action
starts, and reset when the owner-bound repository changes. They are transient
UI state, not persisted records. Existing Firestore owner paths, server
acknowledgement and account restoration remain the persistence boundary.

## Automated checks

- `flutter test test/core/widgets/repository_state_view_test.dart test/features/shared/tasks/task_feedback_view_model_test.dart test/app/feedback_states_test.dart test/app/repository_feedback_test.dart`
- `flutter test integration_test/feedback_states_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/development.json`

The native test runs real app routes/forms with deterministic repository faults.
It verifies loading → network error → retry → empty → inline validation → failed
save/draft retained → successful save, mode isolation and dismiss/navigation.
It does not simulate Firebase networking. The separate data-restoration
integration test verifies real Firestore persistence and owner isolation.

## Manual verification

1. Run the development app against the local Firebase emulators. Sign in with a
   disposable account with no tasks. Open Campus tasks: loading resolves to the
   empty state. Personal remains separate.
2. Choose New task and submit a blank title. Check the inline explanation, focus
   and screen-reader announcement. Enter an invalid date or an end before start;
   saving must remain blocked. Correct the fields.
3. Disconnect the emulator service/network and submit. Check pending feedback,
   disabled repeated submission, and a safe error/uncertain-write message. The
   draft remains and the keyboard stays dismissed. If confirmation is uncertain,
   reconnect and check the record
   before retrying; do not assume it failed or automatically replay it.
4. Reconnect and save a valid task. Check the confirmation and task in Campus.
   Switch to Personal: neither the task nor Campus confirmation should appear.
   Return to Campus, dismiss the confirmation and navigate away/back.
5. Complete/reopen, edit and delete a task. Each acknowledged action confirms in
   the same mode and updates lists/counts. A rejected action shows an error and
   must not claim success.
6. Disconnect, then refresh the dashboard/calendar. Verify loading followed by
   an actionable error, not old counts or an empty success. Reconnect and Retry.
   Confirm the selected mode and calendar period are retained.
7. Sign out and into another account: no previous confirmation or private records
   appear. Sign back into the original account: saved records return, transient
   confirmations do not. Restart the app to verify the same behavior.
8. Repeat with a screen reader, dark theme and large text on a narrow screen.
   Loading, empty, validation, error and success feedback should be readable and
   announced, with retry/dismiss/save actions reachable by scrolling.
