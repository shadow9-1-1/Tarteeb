# FR-P13 â€” User-started focus linked to Personal tasks

Open an unfinished Personal task and choose **Focus on this task**, or open
**Personal â†’ Focus on a task** and choose a task. Selection never starts a timer;
choose **Start focus** explicitly. The existing focus duration settings apply.
Completed, missing, archived and Campus tasks cannot be selected for a new linked
session. The task is re-read when starting. A task's status is never automatically
changed by a focus session.

## Timer and session behavior

This extends the shared FR-S14 timer, retaining one active timer per account on
this device. Pause, Resume and Finish use the same controls. The saved task link
cannot change during a session. A linked Personal session is managed in Personal;
Campus shows a navigation shortcut without exposing the task title or history.
After it is saved, Campus can start its own timer normally.

- Active duration is configured duration minus remaining duration. Paused time is
  excluded, including pauses spanning dates. Manual Finish records only actual
  active time; it never credits the full configured duration.
- Natural expiry records the original UTC deadline, even when the app is reopened
  days later. UI ticks never accumulate seconds. Running timers continue while
  the app is closed, and paused timers remain paused.
- Completed records contain whole seconds, rounded down. Sessions shorter than
  one second produce an explanation and no history record. Breaks do not produce
  focus history. FR-S15 also records unlinked focus in both modes; see
  [finished session records](focus-session-records.md).
- The current task title is shown in saved history when available; the running
  timer retains its start-time title snapshot. History links back to the task.
  If a task is later archived, the session remains stored and opening the task
  uses the normal unavailable-task state.
- The Firebase-backed Personal daily dashboard's focus total includes these records.
  It sums seconds and rounds the total down to minutes. A session is attributed
  to the account-timezone date on which it ended, including across midnight/DST.
  History shows its ending time in the current account timezone.

## Persistence and retry

The existing owner/environment-scoped device timer now stores an optional task
session object: stable session ID, task ID, title snapshot, UTC start/end times,
active milliseconds and a saved-history marker. Older timer records remain valid.
The task link, running/paused state and unfinished save survive navigation and
app recreation. The timer is device-local; active timers do not synchronize
between devices.

Firebase builds write one `FocusDocument` to `users/{uid}/focusSessions/{id}` with
Personal mode, task ID, start/end instants and active seconds. This uses existing
owner-scoped repositories, transactions, link validation, schema and rules; no
new rules or migration are needed for FR-P13. Saved history is cross-device.
The offline demo persists its history in environment/owner-scoped device preferences;
its legacy sample dashboard remains a preview.

Finish first saves a durable pending receipt locally. A failed or uncertain remote
write keeps that receipt and exposes **Retry saving session**. A new timer cannot
replace an unsaved receipt. Retries and restored receipts reuse the same session
ID and reconcile an already committed matching record, avoiding duplicate focus
minutes. The saved marker is persisted only after acknowledgement. Loading/error/
empty/retry states are explicit; account switches discard late UI callbacks.

As with FR-S14, elapsed time depends on the device wall clock. Remaining time is
bounded and a backward clock change cannot produce negative credited time.
Unrelated Personal task schedules, deadlines and checklists remain unchanged.

## Automated verification

Run host tests and native builds sequentially from `TheCode/`:

```sh
flutter analyze
flutter test
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/personal_focus_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

Focused tests live in `test/features/personal/personal_focus_test.dart` and
`personal_focus_widget_test.dart`; existing shared focus and navigation tests
also run. Coverage includes manual starts, elapsed/pause accounting, early finish,
expiry after process recreation, pending saves, duplicate receipts, subsecond
sessions, task validation, owner/environment isolation, dashboard day attribution,
route restoration, Campus privacy and narrow layouts at 3x text scale.

The Android scenario uses only demo Firebase emulators and native device
preferences. It opens a task's focus shortcut, starts and pauses, navigates away,
recreates the app, resumes and finishes, inspects the saved task-linked seconds,
replays a receipt, checks the daily total, and verifies account/mode isolation.

### Verified results — 2026-12-04

- `flutter analyze`: no issues.
- `flutter test`: all 520 tests passed, including 12 new Personal focus tests.
- Focused Personal/shared timer, navigation and architecture run: 37 tests passed.
- Android integration with native preferences and demo Auth/Firestore emulators:
  passed on `emulator-5554`, including reloads, paused-time exclusion, idempotent
  session saving, dashboard totals and account/mode isolation.
- `git diff --check`: passed.

## Manual verification scenario

1. Sign in, create an unfinished Personal task, open it and choose Focus on this
   task. Verify its selection and that no timer starts until Start focus is tapped.
2. Start focus; verify the linked task title. Pause after 20 seconds, wait one
   minute, resume for 10 seconds, then Finish. History should show about 30 focused
   seconds, not the paused minute or the full configured duration.
3. Open the linked task from history. Verify its status, checklist, deadline and
   schedule are unchanged. Check the Personal dashboard's focus total after enough
   sessions to reach one minute; Campus must not include those minutes.
4. Repeat with a running timer and a paused timer, navigating away and restarting
   the app. The task link and state must persist. Let a short session expire while
   the app is closed; history must use its deadline and contain one record.
5. Finish across local midnight and check the history timezone and ending-day
   dashboard total. Change the account timezone and verify local display changes
   without altering stored UTC instants or active duration.
6. Interrupt network connectivity at Finish. Restore it and Retry saving session,
   including after restart. Inspect Firestore: one record for the session ID,
   with no duplicated dashboard minutes. A pending receipt must not be replaced
   by starting a new timer.
7. Select a task, then complete/archive it from another client before Start.
   Starting must fail safely; refresh and choose another task. Complete/archive a
   task during an already-running session and verify its session can still finish.
8. During linked focus, switch to Campus: no Personal task title/history should
   appear. Follow Open Personal focus to manage it. After finishing, Campus must
   be able to start an ordinary timer. Breaks must not create task history.
9. Sign out and use another account. The prior user's timer/history must remain
   private. Return to the original account and verify its saved state. Repeat at
   large text with a small screen, including expanded duration settings.

The manual scenario is provided separately from automated results; device lock,
force-stop and real connectivity interruption remain manual checks.
