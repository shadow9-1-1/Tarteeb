# FR-C17 · Free study slots

Choose **Find study time** from the Campus dashboard, weekly timetable or an
active course. The course link preselects that course. With multiple courses,
choose which one to study. All Campus commitments count toward availability
regardless of which course you select.

[Study slots screen with fictional data](screenshots/study-slots.png)

## How suggestions work

- The finder checks today and the next six dates in the account time zone.
  It starts with 08:00–20:00 and 25 minutes. Change the daily hours and
  duration to refine results. Hours must be in order on the same day, with
  24:00 allowed as an end. The focus timer supports 1–180 whole minutes.
- Results show the earliest future start in each gap, ordered by date and
  time. A session may end exactly when a commitment starts. Overlapping
  blocks occupy their combined interval, including across midnight.
  The finder skips missing local times and sessions that cross a clock
  change so the displayed length matches elapsed minutes.
- The finder uses the same [schedule](schedule-conflicts.md) as the timetable.
  It checks weekly meetings within their terms, exams, saved study plans,
  other calendar blocks and incomplete scheduled tasks. A deadline alone
  takes no time. Personal and archived records stay out of the calculation.
- The timetable repository reads the signed-in owner's profile and paged
  active Campus courses, meetings, tasks and calendar events. Changes to the
  filters and minute ticks run locally. Resume or refresh reloads the schedule.
  Filters are temporary and suggestions are recomputed on entry.
- **Review slot** opens an editable [study session](study-sessions.md).
  The [preview](suggestion-confirmation.md) shows the proposed date, start
  and end. Changing the inputs updates the preview before saving.
  Only **Save study session** writes a record. The app rechecks the current
  course ID, zone, time and availability before writing. If another activity
  now occupies that time, [review the conflict](overlap-warnings.md) and
  adjust the time or explicitly keep the overlap. An inactive course, a
  changed zone or a start in the past requires a new slot. The check and write
  are separate, so simultaneous bookings on two devices could still overlap.
  Existing events stay unchanged. No additional collection or index is needed.

## Manual verification

1. Sign in with two active courses. For tomorrow, add a class from 08:00
   to 09:00 in one course and an exam from 09:30 to 10:30. Leave the rest
   of that morning free.
2. Open **Find study time** from the other course. Set **From** to 08:00,
   **Until** to 11:00 and **Minutes** to 30. Tomorrow should offer 09:00–09:30
   and 10:30–11:00. Try 31 minutes and confirm both disappear. Try 0 minutes
   or reversed hours and check for validation with no stale results.
3. Restore 30 minutes. Review tomorrow's 09:00 slot and cancel. Verify the
   slot remains. Review again and save. Check the course, calendar and focus
   link. The class and exam should be unchanged.
4. Switch to Personal and confirm the finder and saved session are absent.
   Switch back, restart the app and reopen the finder. With the same filters,
   tomorrow's 09:00 slot should be gone and 10:30 should remain.
5. While reviewing a different slot, add a conflicting event in the same
   account on a second device. Save the first draft. Verify the warning,
   cancel, and check that the occupied interval is gone.

## Automated checks

- [Calculation and route tests](../test/features/campus/study_slots_test.dart)
- [Form, retry and stale booking tests](../test/features/campus/study_slots_widget_test.dart)
- [Android and Firebase emulator scenario](../integration_test/study_slots_test.dart)
