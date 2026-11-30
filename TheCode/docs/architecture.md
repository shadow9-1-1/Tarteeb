# Tarteeb architecture

Feature-first organization with four layers inside each feature: presentation,
application (Riverpod state), domain, and data. Shared tasks implement in-memory
create, edit, status and list flows to demonstrate the boundaries. Add other layers when a feature needs
them; do not create empty controller/service abstractions.

`app/config/app_config.dart` validates public development/production settings at
bootstrap. Development injects fictional fixtures; production injects an empty
preview repository until backend integration is implemented. Native flavors and
`APP_ENV` must match. See [environments](environments.md) for setup and signing.

## Project map

All paths below are relative to `TheCode/`, the Flutter project root. The
`android/`, `ios/`, and `web/` folders beside `lib/` host the platform runners;
all three use the same feature code. Run Flutter commands inside `TheCode/`.

```text
lib/
  main.dart                         # Calls the composition root
  app/
    bootstrap.dart                  # Selects repositories through overrides
    demo_tasks.dart                 # Fictional startup fixtures
    tarteeb_app.dart                 # MaterialApp.router / router lifetime
    routing/                        # Routes, access gates and UI preferences
    home_screen.dart                # Mode navigation / app composition
  core/
    theme/app_theme.dart            # Light/dark Material 3 themes
    theme/app_tokens.dart           # Spacing, shape and elevation scales
  features/
    shared/
      tasks/
        presentation/task_list.dart # One UI for both modes and all async states
        application/task_providers.dart
        domain/                     # Task, TaskMode, TaskRepository
        data/in_memory_task_repository.dart
    campus/presentation/campus_screen.dart
    personal/presentation/personal_screen.dart
test/                               # Mirrors the feature layout; app + boundary tests
docs/adr/                           # Architecture decisions
```

Campus and Personal are feature groups under `features/`. Future capabilities
belong in `features/campus/courses/{presentation,application,domain,data}` or
`features/personal/habits/{presentation,application,domain,data}`. Shared product
capabilities such as tasks belong in `features/shared/`, not in `core/`.

## Dependency diagram

Arrows mean source dependency, not runtime response direction. Dashed nodes/edges
describe the planned repository integration. Firebase clients can now be enabled
at bootstrap; task storage remains in memory.

```mermaid
flowchart TD
  bootstrap["app / composition root"] --> modes["Campus and Personal screens"]
  bootstrap --> memory["data / InMemoryTaskRepository"]
  bootstrap --> state["application / Riverpod providers"]
  modes --> view["shared tasks / TaskList"]
  view --> state
  view --> domain["domain / Task, TaskMode, TaskRepository"]
  state --> domain
  memory --> domain
  bootstrap -.-> firebase["Planned: data / FirestoreTaskRepository"]
  firebase -.-> domain
  firebase -.-> sdk["Firebase SDK"]
  bootstrap --> sdk
  bootstrap --> core["core / theme and technical utilities"]
```

## Dependency rules

| Layer | May depend on | Must not depend on |
| --- | --- | --- |
| `app` | All layers for composition, routes and bootstrap | Business rules duplicated from features |
| `core` | Dart, Flutter, technical libraries | `features`, `app`, product-specific models |
| `presentation` | Application providers, domain values, core UI | Repository implementations, Firebase SDK |
| `application` | Riverpod, domain contracts/rules, non-UI core | Widgets, presentation, data implementations |
| `domain` | Dart, domain types and deterministic IANA timezone validation | Flutter, Riverpod, Firebase, SDK serialization types |
| `data` | Domain contracts, SDKs, technical core | Widgets, application providers |

Campus and Personal may depend on shared features but never on each other.
Shared features never import either mode. Features never import `app`.
`test/architecture/dependency_rules_test.dart` guards the current source imports.
Review new conditional imports and code generation explicitly if introduced;
the lightweight guard is not a full Dart dependency analyzer.

Planning schema models and typed repository contracts now live under
`features/shared/planning/domain/`. Converters and owner-bound Firestore adapters
remain in `data/`; application providers depend on the contracts. See
[repository conventions](repository-conventions.md) for server freshness,
acknowledged mutation state, account changes and shared retry feedback.

## State and shared task ownership

`TaskRepository` owns the read/create/update contract. The in-memory adapter snapshots its input,
filters by mode and returns immutable lists. Both task screens invoke the same
`TaskList(mode: ...)` and `tasksProvider(mode)` family. Mode is a query parameter,
not a reason to clone task models, providers, repositories, or widgets.
The Personal dashboard also reads this provider for its preview and completion
progress; focus, habits and planner blocks use a separate injectable Personal source.

Riverpod owns asynchronous loading state and dependency injection. GoRouter owns
the selected mode and independent branch navigators. Visited mode branches stay
mounted, retaining their providers and scroll state until logout removes the
shell; stale results cannot populate another mode. See [navigation](navigation.md)
for guards, onboarding and launch restoration.
`AsyncValue` distinguishes loading, data (including an empty list), and failure.
Screens and `TaskList` render slivers inside the home scroll view so headings
and async states remain scrollable at large text sizes. See the
[design system](design-system.md) for theme and token usage.
Retry invalidates just the current mode's provider and displays loading again.
Raw exceptions and private backend details are never rendered to the user.

`TaskActions` performs writes and invalidates only the affected mode; editor and
detail widgets own pending/error state. Details and dashboard progress derive
from the same task collection. See [shared task flows](shared-task-flows.md).
Future mutations can use `AsyncNotifier` when they require shared mutable state. Keep validation and planning rules in pure domain code;
introduce a use-case class only for reusable or multi-repository business logic.
Do not add pass-through use cases to every read.

## Firebase repository integration (follow-up)

Add `features/shared/tasks/data/firestore_task_repository.dart` implementing the
same `TaskRepository`. Keep document parsing/DTOs in `data/`; convert timestamps,
document IDs and SDK exceptions there, exposing only domain values and typed
failures. Do not pass snapshots or Firebase exceptions through widgets.

`app/bootstrap.dart` now awaits Firebase initialization and provides
`core/firebase/FirebaseClients` through `firebaseClientsProvider`. The next data
adapter will override `taskRepositoryProvider`. Inject the initialized client and authenticated user context;
do not create Firebase singletons in widgets. Bind repository lifetime to the
authenticated session, invalidate task state on sign-out/account change, and
enforce ownership through Firestore security rules as well as query scope.
Mode filtering is not an authorization boundary.

Firebase project/client setup is documented in [Firebase setup](firebase.md).
Auth UI, schema/index design, ownership rules and repository emulator tests
are tracked independently. The [schema/model contract](schema/firestore-schema.md)
now includes strict persistence models, converters, owner-bound transactional writes,
local owner/schema rules and emulator tests. Live rule rollout and UI repository
integration remain follow-up work. This starter does
not claim persistent storage or live synchronization. When those arrive, contract
tests must run against both adapters; SDK behavior needs emulator tests.

## Naming conventions

- Files/folders: `snake_case`; types/enums: `UpperCamelCase`; members/providers:
  `lowerCamelCase`. Provider variables end in `Provider`.
- Screens: `CampusScreen` in `campus_screen.dart`; reusable widgets: `TaskList`.
- Domain contracts: `TaskRepository`; adapters: `InMemoryTaskRepository`, later
  `FirestoreTaskRepository`; domain models: `Task` (no SDK suffixes).
- Stateful application coordinators: `TaskController`; reusable business actions:
  a verb such as `ScheduleTask`. Introduce them only when behavior warrants it.
- Tests end in `_test.dart` and follow `lib/` structure. Use relative imports in
  `lib/`, package imports in tests; avoid barrel files that hide layer crossings.

## References

- [Flutter architecture guidance](https://docs.flutter.dev/app-architecture/guide)
  informs the separation of UI state and repository responsibilities.
- [Riverpod overrides](https://riverpod.dev/docs/concepts2/overrides) supply the
  repository injection mechanism used by bootstrap and tests.
- [Firebase Flutter setup](https://firebase.google.com/docs/flutter/setup) documents
  the environment-specific initialization workflow.

See [ADR 0001](adr/0001-feature-first-layered-architecture.md) for alternatives and
[verification](verification.md) for validation and remaining device checks.
