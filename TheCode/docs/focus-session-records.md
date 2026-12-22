# FR-S15: Finished focus session records

New focus timers in Campus and Personal save finished sessions to the existing
owner-scoped `users/{uid}/focusSessions/{receiptId}` collection. A record contains
the mode, UTC start/end timestamps, actual active duration in whole seconds, and
an optional task or course link. Personal's task selector supplies the task
link. Campus [study sessions](study-sessions.md) supply the course and plan IDs.
Choosing **No linked task** or starting a regular Campus timer creates an
unlinked session. Breaks do not create focus history or contribute focus minutes.

The shared **Saved focus sessions** view shows the 20 most recent records for the
current mode, including both timestamps in the account time zone, duration and a
task or course shortcut when linked. Loading, empty, error/refresh and explicit retry
states are shared across both modes. Completion refreshes the owning mode's
history and dashboard. It does not complete or otherwise edit the linked task.

## Duration and save semantics

- Every new focus timer receives a stable receipt ID before its initial device
  save. Linked timers retain the existing FR-P13 session ID format.
- Actual focus duration is configured duration minus remaining active time,
  excluding pauses. Milliseconds survive pause/resume; the existing history
  schema stores whole seconds by flooring, without rounding up. Natural expiry
  ends at the stored deadline, even if the app returns much later. Manual Finish
  uses the sampled finish time, capped at an already-passed deadline.
- The existing schema requires at least one recorded second. Finishes under one
  second display an explanation and are marked handled without inventing a
  duration or writing a history record. They do not block the next timer.
- A finished pending receipt is persisted on the device before the remote write.
  The repository performs a create-only write at that fixed ID. Conflicts and
  uncertain acknowledgements are accepted only after a server read confirms the
  same owner, mode, links, timestamps, duration and active record. A different
  record at the same ID remains an error.
- The local recorded marker is written after server confirmation. Repeating
  Finish, Retry, restoration, or a lost acknowledgement cannot create another
  record for that receipt. Device demo writes are serialized across adapters.
- While saving, controls are disabled. A failed save retains the finished receipt
  and displays **Retry saving session**. New timers and reset cannot replace a
  pending receipt. There is no automatic write retry loop in the view model.

## Interrupted session restoration

| Interruption | Restore behavior |
| --- | --- |
| Navigate away or background while running | Resume samples the elapsed stopwatch immediately and checks for expiry |
| Close/recreate app while running | Restore the same ID/start and remaining countdown; if expired, save once with the original deadline as end |
| Close/recreate app while paused | Restore the same frozen remainder; time away does not count |
| Close after durable receipt but before remote confirmation | Restore and attempt that same receipt once; failure leaves explicit Retry |
| Remote commit followed by process death before local marker | Reconcile the existing server record, then mark the receipt saved |
| Device receipt write fails | Keep the exact finished values in memory and retry them; do not send a remote write until the receipt is durable |
| Process dies before a failed device write can be retried | Only the last successfully persisted timer can be restored; an unpersisted manual finish cannot be recovered |
| Sign out or switch accounts | Immediately remove the old timer/history from memory; late work cannot publish into the new account; the original account's device timer restores on return |
| Corrupt device timer | Block timer actions and expose Retry or an explicit owner-scoped reset |
| Older unlinked timer without ID/start timestamp | Restore its countdown/paused state but do not fabricate historical timestamps or backfill a session; the next new focus timer records normally |
| Older linked FR-P13 timer | Restore its original task-session receipt and use the same idempotent recording path |

Timers and pending receipts remain device-local, partitioned by environment and
owner. Saved Firebase history is persistent and readable on another device after
sign-in. The offline demo uses device preferences; its prior Personal history
key is retained for compatibility. No Firestore schema/rules migration is needed.
While the timer is loaded, the stopwatch advances its UTC timeline even if
the device clock changes. History shows both UTC offsets when they differ.
After process termination, restoration uses the saved UTC deadline and the
device clock. Credited time stays within the configured duration and the
start/end interval. See [timer verification](focus-timer.md#automated-verification).

## Automated verification

Verified on 2026-12-08: all 51 unit/widget/navigation/architecture tests passed,
including 12 new recording and history tests. Both Android Auth/Firestore
integration scenarios passed together. Static analysis reported no issues;
formatting and diff checks passed. No live project was used. The manual checks
below, including a real OS force-stop and screen reader, remain supplied scenarios.

Run from `TheCode/`:

```powershell
flutter analyze
flutter test test/features/shared/focus test/features/personal/personal_focus_test.dart test/features/personal/personal_focus_widget_test.dart test/app/focus_navigation_test.dart test/architecture
```

The focused additions test unlinked completion in both modes, actual active time,
stable IDs, pause/expiry restoration, failed local and remote writes, uncertain
acknowledgements, process-death receipts, conflicting IDs, account changes,
legacy/corrupt receipts, concurrent demo writes, history errors and mode isolation.

Start an Android emulator, then run the new session integration test and the
existing Personal linked-focus regression against disposable Firebase emulators:

```powershell
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/focus_session_records_test.dart integration_test/personal_focus_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

These tests reject live Firebase configuration. They use actual Auth, Firestore
and native preferences with a controlled clock, UI controls, recreated app/model
instances, replayed pending receipts, and denied foreign-owner access. Auth
fixtures are deleted at teardown; document fixtures remain only in the disposable
emulator. Recreation tests do not claim to execute an OS force-stop.

## Manual verification scenario

1. Sign into a development account with Auth/Firestore emulators. Open Campus
   **Focus timer**, start focus, run for roughly 10 seconds, pause for 20 seconds,
   resume for 5 seconds, then Finish. Verify one history entry with about 15 active
   seconds and start/end timestamps spanning about 35 seconds. Verify one record
   under that uid, with `mode: campus` and null links.
2. Retry/reopen/relaunch and verify the same receipt remains a single record.
   Repeat in Personal with **No linked task**, then with an open task selected.
   Verify the optional task ID and shortcut, unchanged task status, and that
   neither mode displays the other's history.
3. Set a one-minute focus duration. Start, force-stop the app, wait over a minute,
   and relaunch the same installation/account. Verify exactly one record with 60
   active seconds and an end at the saved deadline, not the relaunch time.
4. Repeat a force-stop while paused. Verify the frozen remainder restores and no
   history is created until Finish or resumed expiry. Verify paused time is excluded.
5. Disconnect networking before Finish. After the save fails, verify the finished
   receipt stays visible, **Retry saving session** appears, and starting another
   timer is blocked. Restart offline, then reconnect and retry. Verify one record
   with the original finish values.
6. Sign out during a pending save and sign into another account. Verify the old
   timer/history never appears there. Return to the original account and retry.
7. Try an immediate subsecond Finish and both break types. Verify the documented
   exclusion from history. Check readable timestamps and controls with large text,
   both themes and a screen reader.

The manual scenario is supplied for execution separately from automated checks.
