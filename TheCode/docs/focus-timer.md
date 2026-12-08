# FR-S14 — Focus and break timers

Open **Focus timer** in either workspace. Choose Focus, Short break or Long break,
then Start, Pause, Resume or Finish. Configure durations on the same screen:
focus accepts 1–180 whole minutes; each break accepts 1–60. Inline errors explain
invalid input and are exposed to screen readers. Preferences save to the signed-in
user's existing private profile; the offline demo uses its local preferences.
Changes apply to the next timer, never to an active timer.

One active timer belongs to each account on this device, with an explicit mode.
Both workspaces show that same timer and its owning mode; navigating cannot start
another simultaneous timer. Each focus/break is started explicitly. This feature
does not add automatic Pomodoro cycles or completion alarms. FR-S15 adds saved
focus history in both modes; see [finished session records](focus-session-records.md).

Personal task-linked sessions extend this timer in [FR-P13](personal-focus.md),
including saved session history and retryable pending receipts. The original
countdown and break behavior described here remains available. New unlinked focus
timers now record through FR-S15; breaks remain excluded from focus history.

## State and persistence

- Running: UTC deadline plus the configured duration and remaining milliseconds
  at the last start/resume. Display seconds round up; transitions retain milliseconds.
- Paused: frozen remaining milliseconds, no deadline. Pause/resume is idempotent.
- Finished: zero remaining, no deadline. Manual Finish ends early; natural expiry
  derives the same state from the persisted deadline, including after process death.
- UI ticks only sample the clock. The app-resume observer immediately samples again;
  missed ticks are irrelevant. Time-zone changes do not alter a UTC deadline.
- Device storage is partitioned by environment and owner ID. Signing out immediately
  clears the in-memory timer. Returning to the same account restores its timer;
  running time continues during sign-out/closure, while paused time stays frozen.
- Writes are serialized and duplicate busy actions are ignored. Late reads/writes
  cannot publish into another account. Failed changes retain the previous state and
  show a retryable message. Failed/corrupt restoration exposes Retry and an explicit
  Reset saved timer action scoped to that account on that device.

This is device-local timer state, not cross-device synchronization. It uses the
device wall clock so it survives process termination; manually changing that clock
can affect a running deadline. Remaining time is clamped between zero and the last
saved remaining duration. No background service or notification permission is needed.

## Automated verification

Run commands sequentially from `TheCode/`:

```sh
flutter test test/features/shared/focus test/app/focus_navigation_test.dart
flutter analyze
flutter test
flutter test integration_test/focus_timer_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/development.json
```

Unit tests cover all phases, timestamp arithmetic, millisecond preservation,
idempotence, expiry, clock offsets, invalid data, owner/environment isolation,
restoration, late account-switch operations, duplicate taps and failed writes.
Widget tests cover controls, accessible validation, suspension/resume, restore
recovery, guarded routes, sign-out and a small viewport with 3× text.
Android integration uses real SharedPreferences storage with recreated repositories
and view models, plus a controlled clock and lifecycle transitions; no Firebase
account or notification permission is required.

Verified on 2026-12-03: all 349 unit/widget tests pass (including 23 focused timer
and navigation tests); `flutter analyze` and changed-file formatting checks pass.
The Android development integration test also passes on `Medium_Phone_API_37.0`
using native device preferences (7 seconds of test execution after the build).

## Manual verification

1. Sign in as A (or enter the demo), open Focus timer in Campus. Set focus to 1,
   short break to 2 and long break to 3 minutes; save. Confirm blank, zero, fractions
   and values over the limits show inline errors and cannot be saved.
2. Start focus. Pause after about 10 seconds, wait, and confirm the display stays
   still. Resume; confirm it continues from the paused value. Tap actions quickly
   and confirm they do not reset or duplicate the timer.
3. Change the duration while running and save. The current timer keeps its original
   deadline; the next timer uses the new duration. Select and run both break types.
4. Start a one-minute timer; press Home/lock the device for over a minute. Return:
   it must show Finished and 00:00 immediately. Repeat with less than a minute away
   and confirm the elapsed background time was deducted.
5. Close/force-stop and relaunch with a running timer, then with a paused timer.
   The running one counts elapsed time; the paused one restores the same remainder.
   Change the device time zone and confirm the remaining duration stays consistent.
6. Switch between Campus and Personal while running: the same timer and its original
   mode remain visible. Finish early; zero persists after relaunch. Start a new timer
   in Personal and confirm its mode is Personal.
7. With real accounts, sign out of A and sign into B: A's timer is never displayed.
   Return to A and confirm restoration. Repeat with a slow/failing storage fake in
   tests to exercise error/retry and account-switch races.
8. Enable a screen reader and large text. Verify controls and errors are announced,
   and the screen and expanded duration form remain scrollable.

Device Home/lock, force-stop and screen-reader checks above remain manual checks;
the integration test simulates lifecycle transitions and model recreation.
