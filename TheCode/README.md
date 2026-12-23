# Tarteeb

Smart Planning & Productivity Platform for Campus and Personal planning.

Android defaults to production. **Create account** opens registration and
**Sign in** restores an existing account. Choose Campus or Personal when
setting up a new account. Your plans are stored in your private Firestore
workspace. Device reminders are scheduled locally.
Firebase-enabled Android builds support email/password registration, returning-user
sign-in, secure logout, provider password reset and private profiles; see
[registration](docs/registration.md), [authentication](docs/authentication.md),
and [FR-S03 password reset and verification](docs/password-reset.md).
Accounts explicitly choose a profile-backed Campus or Personal default during
onboarding; see [FR-S04 default mode and verification](docs/default-mode.md).
The latest selected mode and account preferences restore after relaunch; see
[FR-S05 preference restoration and verification](docs/preference-restoration.md).
Authenticated users switch Campus/Personal with the same uid and separate lists;
see [FR-S06 mode switching and verification](docs/mode-switching.md).
Firebase builds show owner-scoped mode dashboards with upcoming activity and
summary counts, and persist task creation and edits; see
[FR-S07 dashboards and verification](docs/dashboards.md).
Task CRUD includes validated due dates and confirmed deletion; see
[FR-S08 task lifecycle and verification](docs/task-crud.md).
Task descriptions, categories, tags, start/end times and effort estimates are
editable in both modes; see [FR-S09 extended task fields](docs/task-attributes.md).
Required fields, dates and optional time intervals show accessible inline
feedback; see [FR-S10 validation and verification](docs/validation.md).
Complete/reopen controls persist status and refresh dashboard counts; overdue
labels are derived. See [FR-S11 completion and verification](docs/task-completion.md).
Both workspaces provide daily, weekly and monthly calendars with account-local
times and stable date-only deadlines; see [FR-S12 calendar and verification](docs/calendar.md).
Both calendars provide a country/year public holiday lookup with independent
loading, saved-date fallback and retry; see
[FR-I05 public holidays and verification](docs/public-holidays.md).
Android/iOS device reminders can be saved, changed and removed from task details
and calendar entries. Permission denial never blocks task creation; see
[FR-S13 reminders and verification](docs/reminders.md).
Both workspaces offer configurable focus and break timers with timestamp-based
pause/resume and owner-scoped device restoration; see
[FR-S14 focus timers and verification](docs/focus-timer.md).
Finished focus sessions save actual active duration and UTC timestamps once,
with optional task links and documented restoration; see
[FR-S15 session records](docs/focus-session-records.md).
Signed-in users can edit their profile name and time zone, choose a theme, and
manage notification preferences from either workspace; see
[FR-S17 profile management and verification](docs/profile-management.md).
Firestore records restore after logout/login through fresh owner-scoped repository
sessions; see [FR-S18 persistence and verification](docs/data-restoration.md).
Both workspaces support [FR-S22 account deletion](docs/account-deletion.md)
through Preferences, with password verification and a server-side removal queue.
From the same screen, signed-in users can [export their data as JSON](docs/data-export.md)
including both workspaces, archives and reminders saved on this device.
Use the globe on the welcome screen, in either workspace or in Preferences
to choose [English, Arabic or the device language](docs/language.md).
Arabic mirrors the interface. Signed-in choices are saved per account on this device.
In Campus, open **Resources** to save course links and notes.
[File attachments](docs/course-files.md) remain available for development
testing only.
In **Campus → Weekly timetable → Import schedule**, review a Zewail City
[SS-to-ical export](docs/university-import.md) and add its weekly classes.
Production Android requires live Firebase. The explicit development demo keeps
tasks in memory and saves onboarding/mode locally. See [routing and access](docs/navigation.md).

## Run from a fresh clone

Use Flutter **3.47.6 stable**, which includes Dart **3.13.5**. `.fvmrc` pins the
exact Flutter release for FVM users; with an existing FVM installation, run
`fvm install` in `TheCode/` and prefix the commands below with `fvm`. Otherwise
install that exact SDK release and check `flutter --version`. Do not install a
separate Dart SDK. `pubspec.yaml` bounds compatibility to Flutter 3.47.x / Dart
3.13.x, pins direct dependencies, and `pubspec.lock` locks transitive dependencies.

For Android, install Android Studio or the Android SDK with command-line tools,
platform-tools, API 36, build-tools 36.0.0 and NDK 28.2.13676358. Use JDK 17 or a
compatible newer JDK supported by Gradle 9.3.1. Run `flutter doctor -v`, review and
accept Android SDK licenses locally with `flutter doctor --android-licenses`, and
start an API 24+ emulator or connect a device with USB debugging enabled.
The pinned Flutter SDK sets Android compile/target API 36 and minimum API 24.

The complete runnable project lives in `TheCode/`. Open this folder in your IDE.
Follow [Firebase setup](docs/firebase.md) to create
`config/production.firebase.local.json` on each development machine.
From the repository root, run the following commands.

```sh
cd TheCode
flutter pub get
flutter doctor -v
flutter devices
flutter run -d <android-device-id>
```

Replace `<android-device-id>` with an ID from `flutter devices` (do not type the
angle brackets). The installed app is **Tarteeb**, ID `com.tarteeb.tarteeb`.
For the separate offline **Tarteeb Dev** app use `--flavor development`.

For a quick web run with Chrome installed:

```sh
flutter run -d chrome --flavor development --dart-define-from-file=config/development.json
```

For Phase 2 Android Firebase runs, use the dedicated project setup and local
define files in [Firebase setup](docs/firebase.md).

See [environments and signing](docs/environments.md) for production builds,
configuration precedence, local overrides and troubleshooting.
Android, iOS and web scaffolds are included and share the Dart code in `lib/`.
For iOS, use a Mac with Xcode and a configured simulator or connected device, then
run `flutter run -d <ios-device-id>` from `TheCode`. The Xcode workspace is
`ios/Runner.xcworkspace`; device signing is configured locally in Xcode.
iOS builds cannot be verified on this Windows host.
Commit `pubspec.lock` so application dependencies stay reproducible. First-time
dependency downloads require network access. Live sign-in and saving plans
require Firebase connectivity. The offline development walkthrough runs locally.

## Keeping local runs responsive

Android builds use a 3 GB Gradle heap, a separate 1 GB Kotlin heap, at most two
Gradle workers and low process priority. These are heap limits, not a cap on
total system or JVM memory. Tests default to one suite at a time through
`dart_test.yaml`; a dedicated CI runner can override this with
`flutter test --concurrency=4`.

Run analysis, tests, screenshot capture and builds sequentially, and avoid
starting tests while an Android build or IDE Gradle import is active. Prefer a
targeted test file during iteration. These settings trade some build/test speed
for lower peak resource use.

A VS Code Java extension can import the Android Gradle project in the background.
If Oracle Java and Red Hat Java are both enabled, disable Oracle Java **for this
workspace** when doing Flutter/Dart work (Extensions > Java by Oracle > gear >
Disable (Workspace)). This avoids the extra Oracle Gradle import while retaining
Dart/Flutter tooling. A failed IDE import reporting `Java heap space` is a
separate problem; reducing heap limits alone does not repair that import.

Existing Gradle/Kotlin processes keep their original memory settings. After
current builds/imports finish or you cancel them, close the IDE, then run
`TheCode\android\gradlew.bat --stop` from the repository root before reopening.
This stops Gradle daemons of the wrapper's version, including any serving other
projects, so do not use it during another build. The next build uses the new
settings. Avoid routine `flutter clean`, which forces expensive recompilation.

Android development and production debug builds passed with these settings during
[Firebase verification](docs/firebase-verification.md); peak memory has not been measured.
See [Gradle configuration](https://docs.gradle.org/current/userguide/build_environment.html),
[Kotlin daemon memory](https://kotlinlang.org/docs/gradle-compilation-and-caches.html)
and [test concurrency](https://github.com/dart-lang/test/blob/master/pkgs/test/doc/configuration.md#concurrency).

## Verify

Run from `TheCode/`:

```sh
dart format --output=none --set-exit-if-changed lib test integration_test tool
flutter analyze
flutter test
flutter build apk --debug --flavor development --dart-define-from-file=config/development.json
flutter build web --dart-define-from-file=config/production.json
```

Pull requests run the pinned-SDK **Flutter quality** status check for formatting,
analysis and unit/widget tests. See [quality checks and required-status setup](docs/quality-checks.md)
for the exact CI commands, failure behavior and branch-protection instructions.

The tests cover real bootstrap, mode separation, immutable repository results,
loading/error/retry behavior, stale asynchronous responses, small-screen layout,
and dependency directions, plus configuration validation and production fixture
isolation. See [environment verification](docs/environment-verification.md) and
[earlier architecture verification](docs/verification.md).

Run `flutter test test/scenarios` for the
[Campus and Personal scenarios mapped to UC-03 through UC-05](docs/feature-scenarios.md).

Run the dedicated Firestore security suite without an Android device:

```sh
npm ci --prefix test/firestore_rules --no-audit --no-fund
npm test --prefix test/firestore_rules
```

See [Firestore access policy, prerequisites and emulator verification](docs/firestore-security.md).

For local notification permission, scheduling edits/removal, past reminders and
timezone checks, use the [Android notification test runner and manual device
matrix](docs/notification-device-matrix.md).

Run the [critical Android end-to-end flow](docs/critical-flow-e2e.md) for signup,
mode selection, task creation/editing/completion, Campus/Personal isolation,
process-restart persistence, login and logout from a clean Firebase emulator state:

```powershell
firebase emulators:exec --only auth,firestore --project demo-tarteeb "powershell -NoProfile -ExecutionPolicy Bypass -File tool/verify_critical_flow.ps1 -Device emulator-5554"
```

## Architecture

- [Shared Platform epic: requirement links, milestone risks, integration paths and demo readiness](docs/shared-platform.md)
- [Campus Experience epic: requirement links, milestone risks, integration paths and demo readiness](docs/campus-experience.md)
- [Personal Experience epic: requirement links, milestone risks, integration paths and demo readiness](docs/personal-experience.md)
- [Personal calendar time blocks and manual verification](docs/personal-time-blocks.md)
- [Personal schedule conflicts and manual verification](docs/personal-conflicts.md)
- [Same-mode overlap warnings and verification (FR-I01)](docs/overlap-warnings.md)
- [Find free calendar intervals within working or study hours (FR-I02)](docs/free-intervals.md)
- [Deterministic pending task order in both modes (FR-I03)](docs/pending-task-order.md)
- [Preview and confirm schedule suggestions (FR-I04)](docs/suggestion-confirmation.md)
- [Personal goals, milestone progress and manual verification](docs/personal-goals.md)
- [Personal projects, task membership and manual verification](docs/personal-projects.md)
- [Reusable Personal routines and manual verification](docs/personal-routines.md)
- [Daily and weekly task and habit repeats](docs/personal-repeats.md)
- [Smart Planning and Integrations epic: requirement links, milestone risks, integration paths and demo readiness](docs/smart-planning-integrations.md)
- [Quality, Security and Release epic: verification issues, CI evidence, milestone risks and release gates](docs/quality-security-release.md)
- [Repository contracts, loading, offline feedback and acknowledged writes](docs/repository-conventions.md)
- [Privacy-safe diagnostics, standard failures and recovery](docs/privacy-safe-diagnostics.md)
- [Local theme, mode and focus preferences](docs/settings.md)
- [Firestore schema v1, models, owner-bound writes and JSON examples](docs/schema/firestore-schema.md)
- [Firestore security rules, emulator tests and CI](docs/firestore-security.md)
- [Phase 1 onboarding demo, screen previews and verification](docs/phase-1-onboarding.md)
- [Phase 1 Campus dashboard, mock data and screen previews](docs/phase-1-campus.md)
- [Phase 1 Personal dashboard, mock data and screen previews](docs/phase-1-personal.md)
- [Shared task editor, detail and list mock flows](docs/shared-task-flows.md)
- [GoRouter routes, access guards and launch restoration](docs/navigation.md)
- [Material 3 theme, design tokens and reusable style usage](docs/design-system.md)
- [Launcher icon, native splash, reduced motion and branding checks](docs/branding-motion.md)
- [Shared input and feedback widgets: variants, validation and accessibility](docs/shared-widgets.md)
- [Feedback states, recovery and manual verification (FR-S19)](docs/feedback-states.md)
- [Search and filter content, persistence and verification (FR-S16)](docs/content-search.md)
- [Completed-task and focus summaries by date range (FR-S20)](docs/productivity-summary.md)
- [Personal task, focus and habit performance summaries (FR-P14)](docs/personal-summary.md)
- [Personal quick notes and task links (FR-P15)](docs/personal-quick-notes.md)
- [Personal Eisenhower matrix (FR-P16)](docs/personal-eisenhower.md)
- [Suggested Personal task order (FR-P17)](docs/personal-task-order.md)
- [Structure, dependency diagram and naming conventions](docs/architecture.md)
- [ADR 0001: feature-first layered architecture](docs/adr/0001-feature-first-layered-architecture.md)
- [Original requirements](../Documents/Tarteeb_SRS_v1.docx)

`lib/app` composes the app, `lib/core` holds technical foundations, and
`lib/features/{shared,campus,personal}` owns product behavior. Both modes use
`features/shared/tasks` with Riverpod state and an injected domain repository.

## Firebase and private configuration

Firebase Core, Auth and Firestore clients are initialized at bootstrap when
explicitly enabled. Development and production have dedicated Firebase projects;
the offline demo remains available. Follow [Firebase setup](docs/firebase.md)
for public config generation, Android debug/release builds and local emulators.
Firebase task screens and dashboards use owner-scoped Firestore persistence. Keep SDK types
in infrastructure/data adapters.

Campus course creation, editing and archiving are documented in
[course management](docs/course-management.md), including validation, linked-record
preservation and the manual verification scenario.
The [course detail page](docs/course-details.md) lists linked assignments and
upcoming events, with stable-ID filtering and navigation/reload verification.
[Assignment creation](docs/assignments.md) adds course-linked tasks with a required
due date, status and priority, including ownership checks and verification steps.
[Assignment sorting](docs/assignment-sorting.md) provides a Campus-only list ordered
by due date or course, with deterministic ties and URL-based sort restoration.
[Campus reminders](docs/campus-reminders.md) schedule local assignment, exam/course
event and class-occurrence alerts, with source edit/archive reconciliation.

The [schema contract](docs/schema/firestore-schema.md) now defines typed document
models, strict converters and an authenticated owner-bound store. The accompanying
owner/schema rules are tested locally; live projects retain the earlier deny-all
baseline until the separate rules rollout. Registration uses the owner-bound
profile store; Firebase task UI repositories persist under the signed-in owner.
Firebase-disabled demo repositories remain in memory and reset across accounts.

Local environment files, generated Firebase config, service-account filenames and
signing keys are ignored. Ignore patterns are a safeguard, not secret detection:
review `git diff --cached` before committing. Never commit credentials, production
exports, private student records or screenshots containing personal information.
Only fictional fixtures belong in tests and demo data.
