# Tarteeb planner

The app opens one planner for every account. Home combines tasks and assignments from both existing storage partitions. Search covers both partitions by default. Existing links still open their original records. New tasks use the project-capable partition, while course assignments retain their course links.

## Navigation

| Control | Action |
| --- | --- |
| Home | See today's completion ring, work in progress and task groups |
| Tasks | Choose a date, swipe five days at a time, filter by status or show all dates |
| Add | Create a task or project, or add an assignment when signed in to a persistent workspace |
| Projects | Edit project details and change task membership |
| Tools | Open planning, study, progress and account features |
| Bell | Review incomplete tasks with deadlines, earliest first |

Tasks without a schedule or deadline appear under Today and All dates. A task scheduled before its deadline appears on both dates. The home ring counts each task once. Checklist bars show the fraction of finished steps. When there is no checklist, the midpoint represents the in-progress status.

## Appearance

[AppTheme](../lib/core/theme/app_theme.dart) supplies typography and control styles. The main action color is violet `#6035E9`. Use white text on filled violet buttons and the theme's primary color for text actions. Light surfaces use white cards, pale lavender navigation and a softly tinted [background](../lib/core/widgets/planner_background.dart). The dark palette keeps the same hierarchy with dark surfaces and lighter text accents.

The mobile planner uses 22 logical pixels of side padding. Content is limited to 840 logical pixels on large screens. The project editor uses a 580-pixel column with a fixed save button and scrollable fields. The welcome screen places the illustration beside the text on wide landscape screens.

## Project storage

The optional project fields are `group`, `description`, `symbol`, `startDate` and `endDate`. Older title-only records remain readable. Dates use YYYY-MM-DD. The end date must be on or after the start date. Deploy the updated [Firestore rules](../firestore.rules) before releasing the new editor to a live Firebase project.

## Previews

[Welcome](screenshots/welcome.png) · [Desktop welcome](screenshots/welcome-desktop.png) · [Home](screenshots/planner.png) · [Tasks](screenshots/tasks.png) · [Add project](screenshots/add-project.png)

Regenerate the offline widget renders with fictional sample data from `TheCode/`.

```sh
flutter test tool/capture_screenshots.dart --dart-define=PLANNER_SCREENSHOTS=true --dart-define=SCREENSHOT_FONT=<flutter-sdk>/bin/cache/artifacts/material_fonts/roboto-regular.ttf
```
