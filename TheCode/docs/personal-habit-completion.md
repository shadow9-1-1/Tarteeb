# FR-P07 â€” Dated habit completion and current streak

Open **Personal â†’ Habits**. Each habit displays its current streak and a
**Completion date** in the habit's saved timezone. Select a scheduled date and
choose **Mark complete**. **Undo completion** corrects a mistake. Today's daily
dashboard provides the same completion state and streak, with a shortcut for
today's occurrence. The list, dashboard and reloaded app read the same records.

## Calendar and streak rules

- Completion dates are strict `YYYY-MM-DD` local dates in the habit's timezone,
  independent of the device/profile timezone and reminder time.
- Today and earlier scheduled dates on/after the inclusive start date can be
  recorded. Future dates, invalid dates and unscheduled dates cannot be marked.
- Current streak counts consecutive **scheduled days**, not elapsed calendar
  days. Rest days neither add to nor break a streak.
- An uncompleted occurrence today is still open. The previous streak remains
  until that local date ends; a missed earlier scheduled day breaks it. If today
  is completed, it adds one to the preceding consecutive scheduled completions.
- Example: a Monday/Wednesday/Friday habit completed Monday and Wednesday has
  streak 2 on Thursday and throughout an unfinished Friday. It becomes 3 when
  Friday is completed, or 0 on Saturday if Friday remains missed.
- Backfilling a missing date and undoing a completion immediately recompute the
  streak. Duplicate retries never add another day. Leap days and DST use local
  calendar dates; even a skipped reminder time can have a completed habit day.
- Schedule edits apply the **current** weekdays and start date to the recorded
  date history. The original logs and their timezone labels remain intact;
  dates no longer scheduled do not count. Changing timezone changes the meaning
  of today, without moving historical date keys. Archived habits cannot receive
  changes; their history remains stored.

## Persistence and concurrency

Firebase builds store one record at:

```
users/{uid}/habits/{habitId}/completions/{YYYY-MM-DD}
```

Fields: `schemaVersion: 1`, `ownerId`, `mode: personal`, `habitId`, `date`,
`timeZone`, `completed`, `createdAt`, `updatedAt`. The canonical path enforces
one record per habit/date. Undo sets `completed: false` on that same record;
recompletion reuses it. No hard delete or incremented streak counter is used.

A transaction reads the latest parent habit, rejects a stale schedule snapshot,
validates the local date, and changes the record only if necessary. Concurrent
identical saves and retries are idempotent. Audit times come from Firestore.
Reads require server-confirmed state. Repositories are bound to the authenticated
login and are revoked on session changes, including logout/login to the same UID.
The offline demo uses session-only records; Firebase provides reload persistence.

`firestore.rules` now authorizes this nested collection only for its owner.
Rules validate canonical date IDs, Personal mode, parent identity, active habit,
scheduled weekday, start date, immutable timezone/audit identity and allowed
fields. The adapter validates exact IANA-local today; rules additionally reject
any date beyond the latest possible current local day (UTC+14). The server date
bound uses Firebase's [timestamp constructor](https://firebase.google.com/docs/reference/rules/rules.timestamp).

**Release requirement:** deploy the updated Firestore rules with the app using
the project's normal release process. Older rules deny this new subcollection.
No migration is required; an existing habit with no logs starts with streak 0.
No live deployment is performed by the implementation tests.

## Interaction and failure states

Progress loading and failed reads display an explicit state with retry, never a
fabricated zero streak. Pending writes disable duplicate actions and date edits.
Failures retain the selected date. An uncertain acknowledgement freezes the
control until **Check saved completion** reloads authoritative state. Streaks
change only after confirmed persistence. Account replacement discards previous
controls and late callbacks. The current-day selection rolls forward with the
clock; a manually selected history date stays selected. Refresh and resume fetch
other-device changes. Completed history can be undone after a weekday edit.

## Automated verification

Run Flutter host tests and native Android builds sequentially:

```sh
flutter analyze
flutter test
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/personal_habit_completion_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

Focused tests: `test/features/personal/habit_completion_test.dart` and
`habit_completion_widget_test.dart`. They cover scheduled-day streaks, missing
history, duplicate dates, daily/weekly schedules, year limits, leap days, local
midnight, DST, schedule edits, undo, failed/uncertain saves, persistence across
widget recreation, owner isolation, and narrow layouts at 3x text scale.

The Android scenario uses only demo Firebase emulators. It records from the
dashboard and habit screen, checks exact date documents, concurrent idempotent
saves, backfill, undo, app recreation, invalid writes and account/mode isolation.

### Verified results — 2026-12-04

- `flutter analyze`: no issues.
- `flutter test`: all 508 tests passed, including 13 new completion/streak tests.
- Focused completion, related-screen and architecture run: all 26 tests passed.
- Android integration on `emulator-5554` with demo Auth/Firestore emulators:
  passed, including unique date records, reloads, undo, privacy and rule rejections.
- `git diff --check`: passed.

## Manual verification scenario

1. In a Firebase emulator build, sign in and create a Personal habit scheduled
   Monday/Wednesday/Friday, starting on an earlier Monday, timezone Africa/Cairo.
2. Open Habits and record the most recent Monday and Wednesday. Check their
   completion labels and the streak. Record the next eligible Friday and check
   that weekends do not count. Compare with the example above using the current
   dates; future dates must stay disabled.
3. Repeat a save rapidly, navigate away/back, and restart. Inspect Firestore:
   there must be exactly one date-keyed document for each completed local date.
4. Undo a middle scheduled date. Verify the streak breaks there and the same
   document changes to false. Recomplete it; verify the streak is restored.
5. Try an invalid date, a future date, a date before the start, and a rest day.
   Verify useful validation and no new documents. Try a leap day and a DST day.
6. Compare the dashboard with Habits. Today's completion and streak must agree.
   Around local midnight, an unfinished scheduled day must break the streak;
   an unscheduled day must not. A historical selection should remain selected.
7. Edit the weekday schedule. Verify logs remain, streak uses the new schedule,
   and stale controls cannot overwrite the updated schedule. Archive the habit
   and verify no further completion actions are available.
8. Interrupt connectivity during a save. Restore it and retry or Check saved
   completion. Verify one record exists and the UI reflects confirmed data.
9. Switch to Campus, sign out, and use a different account. No Personal habit
   history may appear. Repeat the key controls with large text and dark theme.

This is a manual QA scenario, separate from the automated test results.
