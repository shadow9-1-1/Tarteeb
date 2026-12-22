# FR-P08 and FR-P09 — Personal goals and progress

Open **Personal → Goals** to create a goal or edit an existing one.
Enter a title, description and target date. Type a date or choose it from
the calendar. Use **Add milestone** to add up to eight steps. You can save
with no milestones and return to add them later.

Each new milestone starts unchecked. Check or uncheck one on the Goals
screen to save its completion state. Editing the title of a milestone
preserves its identity and completion state. Removing a milestone takes
effect when you save the goal. Removing all milestones leaves the goal open.

The dashboard shows the number of open goals and the progress of the goal
with the earliest open target. Completed goals follow open goals in the list.
A goal is complete when it has at least one milestone and all are checked.
Past target dates are allowed. An open goal becomes overdue the day after
its target date in the profile time zone. A time zone change keeps the
chosen date intact.

## How progress works

Each milestone has equal weight within its goal. The progress bar uses
the exact fraction of completed milestones. The percentage rounds to
the nearest whole number, so two of three completed milestones show
**67%**. Target dates affect the order and overdue labels only.

| Milestones | What you see |
| --- | --- |
| None | **No milestones yet** and a prompt to add one. No bar or percentage appears. |
| None checked | **0%** and an empty bar. |
| Some checked | A count, percentage and partially filled bar. |
| All checked | **100%**, a full bar and a completed goal. |

The editor previews the effect of changes to a saved goal. Cancelling leaves
the saved progress intact. While a checkbox update is pending or fails, the
last confirmed progress remains visible. Reload goals to check an uncertain
save. Each screen calculates progress from the signed-in user's saved
milestones. There is no separate progress field to synchronize.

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

## Manual verification for FR-P09

1. In Personal, create a goal due yesterday with no milestones. Confirm
   that it is overdue and both Goals and the dashboard show **No milestones
   yet** with no progress bar or percentage. Use an account with no other
   open goals for this dashboard check.
2. Edit the goal, add three named milestones and save. Confirm **0%**.
   Check two milestones one at a time. Verify **33%**, then **67%** with
   two of three complete. Reopen the app and check both screens.
3. Check the last milestone. Verify **100%** and a completed goal. Reopen
   a milestone and confirm **67%** and the overdue label return.
4. Add a fourth milestone in the editor. Confirm the preview shows **50%**.
   Discard the edit and verify **67%** remains. Repeat and save to verify
   **50%**. Move the target date to tomorrow and confirm progress is unchanged.
5. Remove every milestone and save. Confirm the empty state returns on
   both screens after a reload. Switch to Campus and verify the Personal
   progress display is absent.

## Automated checks

Run from `TheCode/` with an Android emulator available for the integration test.

```sh
flutter test test/features/personal/personal_goal_test.dart test/features/personal/personal_goal_widget_test.dart
npm --prefix test/firestore_rules test
firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/personal_goals_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
