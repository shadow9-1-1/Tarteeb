# Routing, access and restoration

Production and demo share the [planner interface](design-system.md).
Production opens registration or sign-in from the welcome page and restores
a Firebase profile. Demo entry opens fictional plans without a live account.

`app/routing/app_router.dart` builds the app's single GoRouter. `TarteebApp`
owns the router for its widget lifetime and renders `MaterialApp.router`.
`AppRoutes` centralizes route names and paths:

| Name | Path | Purpose |
| --- | --- | --- |
| `launch` | `/launch` | Wait for navigation preferences and authentication restoration |
| `onboarding` | `/onboarding` | Welcome and account entry points |
| Legacy entry links | `/onboarding/privacy`, `/preview/campus`, `/preview/personal` | Redirect to account entry or the planner |
| `chooseMode` | `/onboarding/mode` | Complete profile setup automatically and offer retry on failure |
| Tools | `/personal/tools` | Planning, study and account actions |
| Projects | `/personal/projects` | Project editor and task membership |
| `register` | `/register` | Firebase account creation or an unavailable preview when Firebase is disabled |
| `signIn` | `/sign-in` | Firebase credential entry; demo access only in offline development |
| `campus` | `/campus` | Unified home |
| `campus-classes`, `campus-deadlines`, `campus-courses` | `/campus/classes`, `/campus/deadlines`, `/campus/courses` | Full Campus collections |
| `campus-course` | `/campus/courses/:courseId` | Course detail |
| `campus-tasks`, `campus-resources` | `/campus/tasks`, `/campus/resources` | Unified task list and course links and notes |
| `personal` | `/personal` | Unified home |
| `personal-tasks` | `/personal/tasks` | Unified task list |
| Personal habits | `/personal/habits` | Create/edit habit schedules; see [FR-P06](personal-habits.md) and [FR-P07](personal-habit-completion.md) |
| `personal-planner` | `/personal/planner` | Interactive daily/weekly task scheduling; see [FR-P03](personal-planner.md) |
| Upcoming activity | `/campus/upcoming`, `/personal/upcoming` | Full upcoming window in Firebase builds; offline demo content otherwise |
| `campus-task-new`, `personal-task-new` | `/{mode}/tasks/new` | Shared new-task editor |
| `campus-task-detail`, `personal-task-detail` | `/{mode}/tasks/:taskId` | Shared task detail and status controls |
| `campus-task-edit`, `personal-task-edit` | `/{mode}/tasks/:taskId/edit` | Shared prefilled editor |

`/` resolves to the appropriate launch destination. Use
`context.goNamed(AppRoutes.personal)` instead of scattering path literals.
Unknown routes have a page-not-found view with a safe home action.

## Account access

At launch, `NavigationController` restores the session. Signed-out accounts
see the welcome screen on first use and sign-in on subsequent visits.
`RegisteredAuthSession` handles live accounts. The development-only
`DemoAuthSession` cannot grant access to production records.

After authentication the router waits for profile setup and preferences.
A new profile receives a storage default automatically. Existing defaults
remain untouched. The router restores a validated local destination from
`from` or opens Home. Sign-out and session expiry remove the protected shell.
No credentials are saved in navigation preferences.

## Planner navigation

Home, Tasks, Projects and Tools share a bottom bar with a central add button.
Both legacy route branches remain available to preserve saved URLs.
`PlannerHome` and `PlannerTasks` read both task providers. Opening a task
uses its original mode and ID so edits reach the correct record. Selecting
a tab does not change the profile's storage default.

## Relaunch and process restoration

`PreferencesNavigationStore` uses `SharedPreferencesAsync` to store a versioned
JSON snapshot: onboarding completion and the last successfully navigated route.
It shares the [settings repository](settings.md) to persist the selected mode as
a stable enum string. Development and production have separate keys. Unknown or
corrupt routes fall back to the selected mode's root (Campus by default);
malformed JSON falls back to a fresh onboarding snapshot in that mode. Writes
are serialized so rapid switching cannot let an older write win. Preference
storage is best effort: a mode-write failure shows a warning and navigation keeps
working; the previous saved mode may be restored next launch.

On a fresh launch:

- An explicit supported deep link takes precedence over the saved mode.
- Without a deep link, restore the last mode after the session gates pass.
  Campus and Personal child routes restore their matching screen.
- A missing/expired session always requires sign-in first, even when a protected
  mode was saved. A valid backend session can proceed immediately after restore.

GoRouter, MaterialApp, the shell page, both navigators and scroll views also have
restoration IDs for Flutter process restoration. This is separate from the
persisted preference used for normal cold launches. On web, the current URL
remains the source for direct links and reloads (Flutter's default hash routing).
Native Universal Links/App Links domain associations are not configured because
this project has no registered link domain yet.

## Verification and references

Run `flutter analyze` and `flutter test` from `TheCode/`. Router tests cover direct
protected links, delayed session restore, onboarding bypass attempts, return URL
validation, sign-out/expiry, independent mode data and scrolling, fresh app
instances reading persisted preferences, Flutter restoration, explicit-link
precedence, startup retry, and production isolation. Existing app and theme tests
continue to exercise both feature screens through the router. Tests inject an
authenticated fake session explicitly; they do not weaken the production guard.

- [GoRouter redirects](https://pub.dev/documentation/go_router/latest/topics/Redirection-topic.html)
- [StatefulShellRoute](https://pub.dev/documentation/go_router/latest/go_router/StatefulShellRoute-class.html)
- [GoRouter state restoration](https://pub.dev/documentation/go_router/latest/topics/State%20restoration-topic.html)
- [Shared preferences](https://pub.dev/packages/shared_preferences)

Personal task focus: `/personal/focus?task={taskId}` preselects a task after sign-in;
see [FR-P13](personal-focus.md). Starting always requires an explicit user action.
