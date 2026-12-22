# FR-P11 — Reusable Personal routines

Open **Personal → Routines → Add routine**. Enter a title, choose **Morning**,
**Evening** or **Custom**, and enter the steps in order. Save the routine to
use it. The type groups routines and leaves them available at any hour.
Titles and step names allow up to 160 characters each. The shared checklist
supports one to eight routine steps.

The Personal dashboard shows how many routines are complete and the next
unchecked step. Open the card to check or uncheck steps. **Start again**
asks for confirmation before clearing the current checks. Editing the routine
keeps today's checks for unchanged steps. New or renamed steps start unchecked.

## Date and storage behavior

The profile time zone determines today. At the next local date, checks appear
empty and the template stays intact. The clock refreshes on resume and once
per minute. Each save checks the current date again. Only the latest day's
checks are stored. The demo uses UTC and session-only storage.

Signed-in users have private [routine documents](schema/firestore-schema.md#routine).
A save checks for concurrent edits and retries reuse the original ID. If a
record changed elsewhere, reload it before trying again. Existing accounts
need no migration. Deploy the updated Firestore rules before live use.

## Manual verification scenario

1. Sign in as A and open **Personal → Routines**. Choose **Add routine** and
   try to save a blank form. Verify both title and step errors.
2. Create a Morning routine called **Get ready** with **Drink water** and
   **Walk**. Create an Evening routine and a Custom routine. Verify their
   type labels and that all three start unchecked.
3. Check **Drink water**. Return to Personal and verify that **Walk** is
   next. Reopen the app and check that the first step is still complete.
4. Check **Walk**. Verify the dashboard counts one completed routine. Open
   the routine and cancel **Start again**, then confirm it. Both steps
   should now be unchecked in the same order.
5. Check **Drink water**, rename the routine and add a step. Verify the
   original check remains after refresh. Resume on the next profile day
   and verify all steps are unchecked. Check one and reload.
6. Switch to Campus and verify routines are absent. Sign in as B and verify
   A's routines are private. Return to A to verify the saved routine.

## Automated checks

Run from `TheCode/` with a local Android emulator for the integration test.

```sh
flutter test test/features/personal/personal_routine_test.dart test/features/personal/personal_routine_widget_test.dart
npm --prefix test/firestore_rules test
firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/personal_routines_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
