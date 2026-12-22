# FR-I02 — Find free calendar intervals

Choose **Calendar → Find free time** in either mode. The form starts on
the selected calendar date and shows its time zone. Enter a date, start and
end in 24-hour time, then choose **Check availability**. Personal calls this
range working hours and Campus calls it study hours.

Each check reads the current account's calendar again. Editing the form clears
the last result. A failed read leaves the inputs available for **Retry search**.
A changed account invalidates the open search. The calculation is read-only.
Use [Preview tasks](suggestion-confirmation.md) to review a separate proposed
change. Only an explicit confirmation can schedule or move a task.
Closing the dialog discards the search and leaves calendar selection unchanged.

## Rules

- Search one local date at a time. The default hours are 08:00–17:00.
  End at 24:00 for midnight at the end of that date. Split overnight searches
  at midnight. Equal or reversed hours and invalid dates fail validation.
- Use the displayed calendar zone, including daylight saving changes.
  Nonexistent wall times are rejected. Repeated wall times resolve the same
  way as the calendar. Results include UTC offsets across a clock change.
  The whole window is searched, including elapsed hours.
- [Personal](personal-conflicts.md) and [Campus](schedule-conflicts.md) use
  the same active intervals and linked overrides as their conflict warnings.
  This includes scheduled work even when it has a separate deadline, Personal
  blocks, Campus classes in term, exams and study sessions. Date-only entries,
  reminders, completed tasks, archived records and other modes occupy no time.
- `FreeIntervals.between` clips busy intervals to the requested range and
  merges overlaps and adjacent intervals. Every remaining positive gap is
  shown once, earliest first. No duration filter applies. The Campus
  [study planner](study-slots.md) uses the same calculation, then fits a
  requested session duration into the gaps.

## Manual verification

1. On a clear Personal date, save blocks from 08:30–10:00, 09:30–10:30
   and 11:00–12:00. In Find free time check 09:00–13:00. Expect only
   10:30–11:00 and 12:00–13:00.
2. Change the end to 10:30. The previous list should clear and a new search
   should show **No free time in these hours**. Set both times to 09:00
   and check for validation. Choose a clear date and 00:00–24:00 to see
   the entire day as one interval.
3. In Campus on the original date, add a weekly class at 09:00–10:00 and
   a deadline at 11:00. Check 08:00–12:00 within term. Expect 08:00–09:00
   and 10:00–12:00. After the term the class should occupy no time.
4. With a signed-in account, disconnect after opening the form. Check that
   a failed read offers retry without claiming free or fully occupied hours.
   Reconnect, retry, reload the calendar and repeat. Check a second account
   with an empty calendar to verify that the previous bookings have no effect.

## Automated checks

Run from `TheCode` with the Android emulator and local Firebase tools available
for the integration test.

```sh
flutter test test/features/shared/calendar test/features/campus/study_slots_test.dart test/features/campus/study_slots_widget_test.dart
firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/calendar_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
