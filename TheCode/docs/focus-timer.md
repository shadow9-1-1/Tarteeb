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

At start and restore, the timer samples UTC. A monotonic stopwatch then advances
that timeline independently of device clock adjustments. Pausing freezes the
remaining duration. Resuming sets a new deadline from that remainder.
After process death or sign-out, the stopwatch is unavailable, so changes to
the device clock can affect restoration. Remaining time stays between zero and
the last saved remainder. No background service or notification permission is needed.

## Automated verification

Run commands sequentially from `TheCode/`:

```sh
flutter test test/features/shared/focus test/features/shared/calendar/timezone_boundaries_test.dart test/app/focus_navigation_test.dart
flutter analyze
flutter test
flutter test integration_test/focus_timer_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/development.json
./tool/verify_focus_resume.ps1 -Device emulator-5554
```

Unit tests cover all phases, timestamp arithmetic, millisecond preservation,
idempotence, expiry, clock offsets, invalid data, owner/environment isolation,
restoration, late account-switch operations, duplicate taps and failed writes.
Widget tests cover controls, accessible validation, suspension/resume, restore
recovery, guarded routes, sign-out and a small viewport with 3× text.
The first Android test uses native preferences, a controlled clock, simulated
lifecycle events and recreated models. The PowerShell script runs a separate
real-time test on a disposable Android emulator. It presses Home for 3 seconds,
returns while running, then presses Home for 60 seconds and returns after expiry.
It requires actual pause/resume callbacks, a zero countdown and a single saved
60-second record with the original ID and deadline after a repeated Finish and
reload. Both tests run without Firebase or notification permissions.

### Time zone and resume checks (#99)

The 150 selected host tests passed on 2026-12-23. The boundary cases cover
New York's spring gap and autumn fold, Firestore timestamp and JSON round trips,
local labels, date-only deadlines on 23- and 25-hour days, clock corrections,
fractional seconds and competing save actions. The Home test passed on
`Medium_Phone_API_37.0` with native preferences. A concurrent run with the
host suite hit an Android input timeout. Run the device checks separately.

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

The PowerShell test exercises Home and resume on an Android emulator. Device
lock, force-stop and screen-reader checks above remain manual checks.
