# FR-P10 — Personal projects

Open **Projects** from the Personal dashboard or the Personal task list.
Choose **Add project**, enter a title and save. Titles are trimmed and the
form checks for blank, overlong or duplicate names in the loaded list.

Use **Assign project** on an unassigned task, choose a project and select
**Save changes**. Use **Change project** to move the task or select **No
project** to remove its membership. These controls also appear in Personal
task details once a project exists. **New task** opens the normal Personal
task editor. New tasks start unassigned.

The project list includes completed tasks and empty projects. Open tasks
come first, ordered by due day. The dashboard previews up to three projects,
prioritizing those with the most overdue tasks. Date-only deadlines become
overdue the next day in the profile time zone. Timed deadlines use the
stored instant. Completed tasks never count as overdue.

## Storage and recovery

Each project belongs to one signed-in account. Each Personal task can have
one optional `projectId`. A rename changes the project title and keeps its
ID. Assignments update the task link in a transaction that checks the
destination and previous membership. Repeating the same move is safe.
A competing move requires refreshing the list. Removing a link preserves
the task, its checklist, dates, notes, status and completion time.

If a project is no longer available, its tasks remain visible under
**Unassigned tasks** with a warning. Choose another project or clear the
link. **Refresh projects** reloads the projects and tasks after an external
change. The demo uses in-memory data for the session and UTC for project dates.

The [v1 schema](schema/firestore-schema.md) supports existing tasks with no
project link. No migration is required. Deploy the updated Firestore rules
before enabling the feature against a live project.

## Manual verification scenario

1. Sign in as A. In Personal, create **Paint** due yesterday and **Shop**
   due today. Add a checklist to Paint and complete Shop.
2. Open **Projects**. Confirm that both tasks are unassigned. Try a blank
   title, then create **Home**. Assign both tasks to Home. Check for one
   completed and one overdue task in the project and dashboard.
3. Rename Home to **House**. Reopen the signed-in app. Check the new name,
   both tasks, Paint's checklist and Shop's completed status.
4. Create **Garden**. Open Paint and change its project to Garden. Check
   that House contains Shop and Garden contains Paint. Cancel a change and
   verify the grouping stays the same.
5. Select **Change project → No project → Save changes** on Paint. Refresh.
   Paint should be unassigned, Garden empty and Shop still in House.
6. Switch to Campus and verify the Projects controls and Personal tasks
   are absent. Sign in as B and confirm A's projects are private. Return to
   A and verify that the memberships persisted.

## Automated checks

Run from `TheCode/` with a local Android emulator for the integration test.

```sh
flutter test test/features/personal/personal_project_test.dart test/features/personal/personal_project_widget_test.dart
npm --prefix test/firestore_rules test
firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/personal_projects_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```
