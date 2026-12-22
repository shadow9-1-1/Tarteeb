# FR-I01 — Same-mode overlap warnings

The app checks a proposed interval before saving a Personal time block,
scheduling or reopening a timed task in either mode, creating a Campus exam
or study session, or creating or editing a weekly class. This includes
editable study suggestions. The offline Campus demo checks the current
session's tasks and sample classes and exams.

**Schedule conflict** names the proposal and each conflicting event and
shows their shared time in the displayed time zone. **Show more conflicts**
expands long lists. **Adjust time**, Back or dismissing the warning makes
no change. **Keep both** (or **Keep all** for multiple conflicts) requests
a second check before saving. A new, renamed or moved conflict triggers a
fresh warning. If the conflict has disappeared the proposal can proceed.
A failed read offers **Retry check** or **Keep editing**. Changing accounts
invalidates the pending decision.

## Calculation and persistence

- The existing [Campus](schedule-conflicts.md) and [Personal](personal-conflicts.md)
  projections select active scheduled intervals under the current account
  and mode. Campus includes recurring classes in their own time zones and
  terms. A recurring proposal reports its first intersection per saved source.
- Intervals overlap when each start is strictly before the other end.
  Adjacent intervals, point deadlines, archived records, completed tasks
  and the edited event itself are excluded. The overlap is the later start
  through the earlier end. Results sort by overlap start and stable identities.
- `ScheduleReview.confirm` compares occurrences by source, identity, name,
  actual endpoints and display zone. The caller writes through its existing
  repository only after approval. Consent is local to that submission.
  There is no persisted conflict flag or schema change. Another client could
  still change the schedule between the last read and the write.

## Manual verification

1. In Personal create **Read** from 09:00 to 10:00. Propose **Walk** from
   09:30 to 10:30. Check that Read and the 09:30–10:00 overlap appear.
   Choose Adjust time. Verify the draft survives and Walk has not been saved.
   Change Walk to 10:00–10:30. It should save without a warning.
2. Create **Call** inside Read. Choose Keep both. Reload and verify both
   titles and their original times. Schedule a Campus task at the same time
   on an otherwise empty Campus day. Personal records should be absent.
3. In Campus create a weekly class and propose a study session during its
   second occurrence. Check the course and class name, adjust, resubmit
   and keep the overlap. Edit the class without moving it into another
   conflict and verify it never names itself.
4. While a warning is open, rename its conflicting task on another device
   signed in to the same account. Choose Keep both. Verify the new name
   appears and no write occurs until the updated warning is accepted.
5. Try a save with the server unavailable. Check the draft remains, restore
   access, retry the check and dismiss the warning. Verify no duplicate.
   Switch accounts and confirm the other account's titles are absent.

## Automated checks

Run from `TheCode`. Android integration tests require a local emulator.

```sh
flutter test test/features/shared/calendar/schedule_review_test.dart test/features/shared/calendar/schedule_review_widget_test.dart test/features/campus/study_slots_widget_test.dart test/features/personal/personal_schedule_widget_test.dart
firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/personal_time_block_test.dart integration_test/timetable_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
