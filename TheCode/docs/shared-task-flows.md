# Shared task mock flows

This page describes the offline demo. Firebase-enabled builds now use private,
durable task records and mode dashboard summaries; see
[FR-S07 behavior and verification](dashboards.md). Form/navigation behavior is
shared, while the in-memory lifecycle below applies only to the demo.

Both Campus and Personal use the same task list, detail screen and editor.
Open either mode's task list, select **New task**, enter a title, choose a priority
and status, then save. The new task appears at the top of that mode's list.
Select any row to see its notes, change status, or open the prefilled editor.
The Personal dashboard's task rows also open details.

## Controls and feedback

- Title is required; empty and whitespace-only values are rejected in both the
  form and repository. Saved titles and notes are trimmed.
- Notes are optional. Priority is Low, Normal or High; status is To do,
  In progress or Completed.
- Creation returns to the list; editing returns to detail. Successful writes
  show a snackbar, and completion updates Personal dashboard progress.
- Save/status actions disable while pending. A failed save preserves the draft
  and shows a sanitized error so the user can retry.
- Cancel, the form's back button and system back ask before discarding a dirty
  draft. Keeping the editor open preserves the input.
- Missing tasks and IDs from another mode show a task-not-found state.
- Fields, chips and action buttons wrap at larger text sizes. The page scrolls
  above the keyboard and is capped at 800 logical pixels on wide screens.

## Data ownership

`TaskRepository` defines mode-scoped reads, creation and updates.
`InMemoryTaskRepository` stores an internal mutable copy and returns immutable
snapshots. It generates unique IDs, inserts new tasks first, and rejects
updates to absent IDs or IDs belonging to another mode. Edits preserve identity
and mode. `Task.isCompleted` derives from the status; the legacy constructor
argument remains supported for existing sample fixtures.

`TaskActions` sends writes through the injected repository and invalidates only
the affected `tasksProvider(mode)`. Details derive from this same collection
using `taskProvider((mode, id))`; the dashboard has no separate task copy.
Widgets own their transient form, pending and feedback state.

Everything is in memory for the app's lifetime. Restarting the app restores
fixtures and discards new/edited tasks. There is no Firebase connection, durable
storage, account-specific storage or calendar scheduling. A stale link to a
new task from a previous session safely shows the not-found state.

## Routes

The following protected routes exist under both `/campus` and `/personal`:

| Suffix | Screen |
| --- | --- |
| `/tasks` | Task list and create action |
| `/tasks/new` | New-task form |
| `/tasks/:taskId` | Task detail and status controls |
| `/tasks/:taskId/edit` | Prefilled editor |

Known task destinations are allowlisted for sign-in return links and saved
navigation. Switching modes retains each branch; task writes never transfer
items between modes.

## Verification

- `flutter test --concurrency=1 --reporter expanded`: all 92 tests passed.
- Tests cover blank titles, trimmed input, unique IDs, immutable snapshots,
  cross-mode rejection, create/edit/status navigation, progress refresh,
  discard confirmation, guarded links, pending writes and retry after failure.
- Widget layouts cover 320 x 568 at 3x text and 1280 x 900, light/dark themes,
  including save-button access with the keyboard visible.
- Five offline widget renders were visually reviewed. They are layout evidence,
  not physical-device or browser captures.
- Heavy checks ran sequentially; no Android/Gradle build was launched.

Regenerate previews from `TheCode/`:

```sh
flutter test tool/capture_screenshots.dart --concurrency=1 --dart-define=TASK_SCREENSHOTS=true --dart-define=SCREENSHOT_FONT=<flutter-sdk>/bin/cache/artifacts/material_fonts/roboto-regular.ttf
```

| Preview | Image |
| --- | --- |
| List | [Personal task list](screenshots/task-list.png) |
| Detail | [Task detail](screenshots/task-detail.png) |
| Create | [New task](screenshots/task-create.png) |
| Edit, wide | [Wide editor](screenshots/task-edit-wide.png) |
| Edit, dark | [Dark editor](screenshots/task-edit-dark.png) |
