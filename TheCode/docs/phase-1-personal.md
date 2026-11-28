# Phase 1 Personal dashboard

The protected `/personal` screen shows a fictional day with task progress,
today's task preview, focus minutes, habit completion and streaks. Quick actions
open `/personal/tasks` and `/personal/planner`; both have a dashboard return link.
The planner includes timed errands, a focus block and personal time.

## Data and boundaries

- `app/demo_tasks.dart` supplies six Personal tasks, two complete.
  The shared `Task.isCompleted` getter derives from task status.
- `tasksProvider(TaskMode.personal)` supplies both the dashboard and full list.
  `personalTaskProgressProvider` derives completion from that same collection;
  an empty list reports 0%, and Campus tasks never enter the calculation.
- `personalSourceProvider` and `personalDataProvider` supply the fixed sample
  day, 25 of 60 focus minutes, three habits and four planner blocks.
  Override the source to demonstrate loading, failure or empty data.
- Bootstrap injects empty Personal data and tasks for production. Demo fixtures
  require no network, account credentials or backend initialization.
- Task and wellbeing requests have independent loading/error/retry states.
  Raw exception details are not shown.

Tasks now support [shared create/edit and status flows](shared-task-flows.md)
in memory. Habits and focus remain read-only previews; no timer runs and no
reminders or calendar connections are created. The labelled sample
day is fixed rather than derived from the device clock. Future date-aware task
filtering and persistence belong to the shared task application/domain layers.

## Layout and navigation

The dashboard is capped at 1200 logical pixels. At 800 available pixels and
ordinary text sizes it uses two columns; smaller widths or enlarged text use a
single scrollable column. Quick actions wrap. Cards use the existing Material 3
tokens and light/dark themes. Progress indicators expose numeric accessibility
values, and task/habit status has text or icon labels.

Both new routes belong to the Personal navigation branch and destination
allowlist. They remain guarded before sign-in and are retained across mode
switches.

## Verification

- `flutter analyze`: no issues.
- `flutter test --reporter expanded`: 78 tests passed.
- Personal tests cover navigation from every task/planner action, guarded deep
  links, mode retention, progress calculations, loading, sanitized errors,
  independent retries, and empty states.
- Layout tests cover 320 x 568, 568 x 320 and 1280 x 900, light/dark themes,
  and text scaling up to 3x. They check overflow, text clipping and column layout.
- Six offline widget renders were visually reviewed. These are not physical
  device or browser captures; native device verification remains separate.

Regenerate the renders from `TheCode/`:

```sh
flutter test tool/capture_screenshots.dart --dart-define=PERSONAL_SCREENSHOTS=true --dart-define=SCREENSHOT_FONT=<flutter-sdk>/bin/cache/artifacts/material_fonts/roboto-regular.ttf
```

| Preview | Image |
| --- | --- |
| Phone viewport | [390 x 844](screenshots/personal-dashboard-mobile.png) |
| Full single-column content | [390 x 2100](screenshots/personal-dashboard-full.png) |
| Wide dashboard | [1280 x 1100](screenshots/personal-dashboard-desktop.png) |
| Dark dashboard | [1280 x 1100](screenshots/personal-dashboard-dark.png) |
| Daily planner | [Planner](screenshots/personal-planner.png) |
| Full task list | [Tasks](screenshots/personal-tasks.png) |
