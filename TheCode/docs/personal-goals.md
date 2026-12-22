# FR-P08 — Personal goals

Open **Personal → Goals** to create a goal or edit an existing one.
Enter a title, description and target date. Type a date or choose it from
the calendar. Use **Add milestone** to add up to eight steps. You can save
with no milestones and return to add them later.

Each new milestone starts unchecked. Check or uncheck one on the Goals
screen to save its completion state. Editing the title of a milestone
preserves its identity and completion state. Removing a milestone takes
effect when you save the goal. Removing all milestones leaves the goal open.

The dashboard shows the number of open goals, the earliest open target
and its milestone count. Completed goals follow open goals in the list.
A goal is complete when it has at least one milestone and all are checked.
Past target dates are allowed. An open goal becomes overdue the day after
its target date in the profile time zone. A time zone change keeps the
chosen date intact.

## Persistence and recovery

Signed-in accounts store goals under `users/{uid}/goals/{id}`. The app
writes the whole goal in one transaction. A failed save retains the draft,
and retrying a creation uses the same document ID. If another edit has
already changed the goal, close the draft, select **Refresh goals** and
reopen the saved version. The demo keeps goals in memory for the session
and uses UTC.

The new collection uses the [v1 schema](schema/firestore-schema.md).
Existing accounts start with an empty list. No data migration is needed.
Deploy the updated Firestore rules before using the feature on a live project.

## Manual verification scenario

1. Sign in as A, open **Personal → Goals → Add goal** and submit a blank
   form. Verify the inline errors. Enter **Read a novel**, a description
   and an invalid date such as **2027-02-29**. Confirm the date is rejected.
2. Pick today, add **Choose a book** and **Finish reading**, and save.
   Verify both milestones are unchecked and the goal is due today.
3. Check **Choose a book**. Edit the goal title, description and date.
   Choose yesterday, rename the checked milestone and save. Verify the
   checked state remains, the date is unchanged by navigation and the
   Personal dashboard shows one of two milestones complete and an overdue target.
4. Reopen the signed-in app. Check both milestones, then undo one. Verify
   the goal moves between completed and open and the dashboard follows.
   Remove a milestone and cancel the edit. Confirm the saved version remains.
5. Create a second goal with no milestones. Confirm it stays open. Add a
   milestone with the same title as one on the first goal and check it.
   Verify that the first goal is unchanged.
6. Switch to Campus. Verify the Goals control and preview are absent.
   Sign in as B and verify A’s goals are absent. Return to A and check that
   the edits and completion states survived.

## Automated checks

Run from `TheCode/` with an Android emulator available for the integration test.

```sh
flutter test test/features/personal/personal_goal_test.dart test/features/personal/personal_goal_widget_test.dart
npm --prefix test/firestore_rules test
firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/personal_goals_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
