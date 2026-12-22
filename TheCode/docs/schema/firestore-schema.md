# Firestore schema v1

This schema defines private user, task, course, course resource, meeting, habit, goal, project, routine, focus-session and
calendar-event documents. Models and codecs live in
`lib/features/shared/planning/data/`. They form a shared persistence contract;
the existing Campus/Personal dashboard fixtures remain presentation/demo data.
`TaskDocument.toDomain()` maps the existing task UI fields without introducing
Firebase types into domain or application layers. Firebase-enabled task screens
and mode dashboards now use these repositories; see
[FR-S07 behavior and verification](../dashboards.md).

## Ownership and paths

| Entity / Dart type | Document path | Mode |
| --- | --- | --- |
| User / `UserDocument` | `users/{uid}` | Profile has `defaultMode` only |
| Task / `TaskDocument` | `users/{uid}/tasks/{id}` | `campus` or `personal` |
| Course / `CourseDocument` | `users/{uid}/courses/{id}` | `campus` |
| Course resource / `CourseResourceDocument` | `users/{uid}/courseResources/{id}` | `campus` |
| Course file / `CourseFile` | `users/{uid}/courses/{courseId}/materials/{fileId}` | `campus` |
| Meeting / `MeetingDocument` | `users/{uid}/meetings/{id}` | `campus` |
| Habit / `HabitDocument` | `users/{uid}/habits/{id}` | `personal` |
| Goal / `GoalDocument` | `users/{uid}/goals/{id}` | `personal` |
| Project / `ProjectDocument` | `users/{uid}/projects/{id}` | `personal` |
| Quick note / `QuickNoteDocument` | `users/{uid}/quickNotes/{id}` | `personal` |
| Routine / `RoutineDocument` | `users/{uid}/routines/{id}` | `personal` |
| Focus / `FocusDocument` | `users/{uid}/focusSessions/{id}` | `campus` or `personal` |
| Calendar / `CalendarDocument` | `users/{uid}/calendarEvents/{id}` | `campus` or `personal` |

`uid` is the Firebase Authentication user UID, never an email or caller-selected
destination. Each document repeats `ownerId` so decoding can verify it against
the parent path. A profile's document ID equals its owner. Other IDs are stable,
opaque Firestore auto IDs or caller-generated idempotency IDs. IDs are 1–128
characters, have no slash/control characters or surrounding whitespace, and
cannot be `.`, `..` or reserved `__…__` names. IDs are not stored in the payload.

General document writes go through `OwnerDocumentStore`, constructed with authenticated
`FirebaseAuth` and `FirebaseFirestore` clients from the same Firebase app. It
captures the current UID, derives paths internally and checks the current UID
before/after asynchronous work and before each transaction write. It rejects
foreign-owner models and stale sessions. Callers cannot pass a destination UID
or path. Recreate the store and clear user-scoped application state on account
change. Server rules also enforce ownership, including when a caller bypasses
the Dart store. Client validation alone is not a security boundary. FR-S04's
`FirebaseDefaultModeRepository` uses a dedicated owner-checked transaction to
update only the initial mode, completion marker and audit timestamp, preserving
concurrent changes to other profile fields.
FR-S05's `FirebaseAccountSettingsRepository` likewise patches only preferences
and the audit timestamp, filling missing legacy preference defaults on writes.

Profiles need not exist before their child documents. This avoids making profile
creation ordering a prerequisite for every authenticated operation. No data is
shared between users in v1. Cross-owner read/write, root-level writes, unknown
collections, nested unrecognized subcollections and broad collection-group
queries are denied by the supplied rules. An owner may read either of their own
modes; mode is organization, not another user's authorization boundary.

## Common fields and versioning

Every field below, and every entity field in the following tables, must be
present, except the additive optional profile fields `defaultModeSelected`,
`lastMode`, `focusSettings` and `gradingScale`, the optional course field `grade`
and the extensions described below. FR-S05 reads missing legacy `defaultMode`, `theme`,
`timeZone` and `notificationsEnabled` with documented safe defaults; new writes
still require valid values for these fields. Identity/audit fields stay required.
“Nullable” means an explicit `null`, not an omitted key. Missing,
unknown and incorrectly typed fields are rejected. No numeric/string coercion
or enum fallback is performed (course credits accept finite numeric values).

FR-P02 additionally permits an optional `checklist` field on Personal tasks only.
It contains an `items` map of up to 8 IDs to `{title: string, completed: boolean}`
and an `order` list containing each item ID exactly once. IDs are unique within
the task and match `[A-Za-z0-9_-]{1,64}`; titles contain
1–160 nonblank characters. The client uses stable random IDs and trims titles.
Absent fields decode as an empty checklist, so existing documents need no rewrite.
See [Personal tasks and checklists](../personal-tasks-checklists.md) for concurrency,
form behavior, limits and verification.

[FR-C16](../assignment-subtasks.md) uses the same validated step structure
in a separate optional `subtasks` field on Campus tasks with a non-null
`courseId`. The assignment document ID and subtask ID together identify a
step. Missing `subtasks` means no steps. Personal tasks reject this field,
and Campus tasks reject `checklist`. Each step has an independent completion
flag. A toggle updates the latest saved step map and `updatedAt` in a
transaction. The assignment's `status` and `completedAt` stay unchanged.
Deploy compatible readers and rules before writing the new field. No index
change or migration of existing tasks is required.

| Field | Firestore type | Convention |
| --- | --- | --- |
| `schemaVersion` | integer | Exactly `1`; unknown versions fail closed |
| `ownerId` | string | Must equal authenticated UID and path owner; immutable |
| `createdAt` | timestamp | Server timestamp on create; immutable |
| `updatedAt` | timestamp | Server timestamp on every write; not before creation |
| `mode` | string | Required on every entity except profile; immutable |
| `archived` | boolean | Required on every entity except profile; soft removal |

Models accept null audit timestamps for new drafts. The write boundary replaces
both audit fields on create with `FieldValue.serverTimestamp()`. Updates preserve
the stored `createdAt` and replace `updatedAt` with the server sentinel. Rules
require the corresponding values to equal `request.time`; device clocks cannot
forge audit history. Updates use transactions and must carry the original
creation time and mode. Duplicate creates and updates to missing documents fail.

On pending local Firestore snapshots, only audit timestamps may be null, and only
when `snapshot.metadata.hasPendingWrites` is true. The model exposes
`hasPendingTimestamps`; no decoder invents a current time. Event/schedule instants
must always be concrete. Portable JSON describes resolved documents, not pending
local snapshots. Future incompatible fields require a new schema version and an
explicit trusted migration; v1 decoders must not guess their meaning.

## Time, date and recurrence conventions

- Instants (`dueAt`, event/focus bounds, audit times) are native Firestore
  `Timestamp` values. Dart exposes UTC `DateTime`; constructors normalize offsets.
  Microseconds are preserved. Unsupported submicrosecond values are rejected
  instead of silently truncated. Supported UTC years are 1–9999.
- [Example JSON](examples.json) uses canonical UTC ISO strings emitted by
  `DateTime.toIso8601String()`, including `Z` and millisecond/microsecond fractions.
  JSON strings are converted by `fromJson`; Firestore maps must use `Timestamp`,
  never date strings or integer milliseconds.
- Date-only values use validated Gregorian `YYYY-MM-DD` strings. They do not
  become midnight UTC instants, so changing a profile timezone cannot move a
  date-only deadline to the preceding day. Leap days and month lengths are checked.
- Recurring meetings/habits use an IANA `timeZone`, weekday numbers 1 (Monday)
  through 7 (Sunday), and local minutes from midnight. The pinned `timezone`
  package's full database validates actual zone names, including aliases. Rules
  use a generated allowlist from the same database. After updating that package,
  run `dart run tool/sync_firestore_timezones.dart` and review the rules diff.
- Meeting term dates are inclusive. Meetings do not span midnight in v1; split
  such a schedule into two meetings. `endMinute = 1440` means the next midnight.
  Timed calendar/focus intervals use inclusive start, exclusive end, and must
  have `end > start`.
- Recurrence expansion and DST ambiguity policies are scheduler work. This schema
  preserves local wall-clock intent rather than prematurely converting recurring
  meetings into a fixed UTC offset. Changing a profile zone does not rewrite an
  existing entity's saved timezone.

## Entity fields

### User

| Field | Type / validation |
| --- | --- |
| `displayName` | Nonblank string, max 80 |
| `timeZone` | Known IANA name |
| `defaultMode` | `campus` or `personal` |
| `defaultModeSelected` | Optional boolean; missing/false requires explicit onboarding selection; true marks a confirmed initial choice |
| `lastMode` | Optional `campus` or `personal`; latest explicitly selected mode, falling back to `defaultMode` |
| `focusSettings` | Optional map: session minutes 1–180, short/long breaks 1–60, sessions before long break 1–12, boolean auto-start breaks/sessions and sound |
| `gradingScale` | Optional map of 2–16 unique grade labels to finite numeric points from 0 to 100, with a positive maximum. Absence selects the default 4.0 scale. |
| `theme` | `system`, `light`, `dark` |
| `notificationsEnabled` | Boolean preference, not an OS permission grant |

Firebase Auth remains authoritative for email, credentials and account state.
Profiles never store passwords, provider tokens, privileged roles or service keys.

### Task

| Field | Type / validation |
| --- | --- |
| `title` | Nonblank string, max 160 |
| `notes` | String, max 10,000; empty allowed |
| `status` | `toDo`, `inProgress`, `completed` |
| `completedAt` | Optional nullable instant; server-recorded on completion, preserved through edits and cleared on reopen. Absent/null on legacy undated completions. See [FR-S20](../productivity-summary.md). |
| `priority` | `low`, `normal`, `high` |
| `dueAt` | Nullable instant |
| `dueDate` | Nullable local date; mutually exclusive with `dueAt` |
| `startsAt`, `endsAt` | Both null or a valid timed interval |
| `estimatedMinutes` | Nullable integer, 1–1440 |
| `category` | Nullable nonblank string, max 80 |
| `tags` | Up to 10 distinct nonblank strings, max 32 each |
| `courseId` | Nullable same-owner course ID; Campus only |
| `projectId` | Optional same-owner project ID for Personal tasks. Omit for unassigned tasks. |
| `repeat` | Optional Personal deadline rule with `frequency` (daily or weekly), `start` (first due date) and `completed` (distinct local dates). Requires `dueDate`. |

For a repeating task, `dueDate` identifies the saved occurrence for the
status and checklist. The repeat start stays fixed when completing later
dates. The saved date is in `completed` exactly when its status is completed.
The next occurrence starts with an unchecked checklist. The server records
a new `completedAt` when completing a different date. The rule is absent on
older records. See [Personal repeats](../personal-repeats.md).

No deadline is represented by both due fields being null. Completion is the
single `status` field, not a second potentially contradictory boolean. Scheduled
bounds do not imply completion. FR-S09 exposes description (`notes`), category,
tags, scheduled bounds and estimated effort through the shared task model and
form. See [extended task fields](../task-attributes.md) for validation and verification.

### Course

| Field | Type / validation |
| --- | --- |
| `code` | Nonblank string, max 24 |
| `title` | Nonblank string, max 160 |
| `term` | Nonblank string, max 80 |
| `instructor` | String, max 120; empty allowed |
| `room` | String, max 80; empty allowed |
| `color` | `#RRGGBB` hex string |
| `credits` | Nullable finite number, 0–30; Dart normalizes to double |
| `grade` | Optional grade label matching `[A-Z0-9][A-Z0-9+.-]{0,11}`. Omit for ungraded. |

FR-C13 uses the same label format for scale keys. New and changed grades
must belong to the owner's current scale. A scale change leaves existing
course grades intact. The [GPA estimate](../gpa-estimator.md) excludes
unmatched grades. Deploy compatible readers and rules before enabling
writes because older strict readers reject unknown fields. No backfill,
stored aggregate or extra index is needed.

Course codes are display values, not unique keys. IDs are the stable identity
across course edits and repeated terms.

### Course resource

| Field | Type / validation |
| --- | --- |
| `courseId` | Immutable relative ID of an active Campus course belonging to the same user |
| `url` | Nullable HTTP or HTTPS URL with host, up to 2,048 characters. Embedded credentials and whitespace are rejected. |
| `notes` | Plain text up to 10,000 characters. A nonblank note is required when `url` is null. |

[FR-C14](../course-resources.md) uses stable document IDs for independent
attachments. The per-course query filters by `mode`, `archived` and `courseId`
and pages by document ID. Archive preserves the record. Course renames and
grade updates leave attachments unchanged.

### Course file

[FR-C15](../course-files.md) stores metadata at
`users/{uid}/courses/{courseId}/materials/{fileId}`. Read the exact
subcollection in document ID pages. No composite index is needed.
The authenticated Function checks the active Campus parent and deletion
lock before publishing metadata. Client writes are denied.

| Field | Meaning |
| --- | --- |
| `ownerId`, `courseId`, `mode` | Verified UID, parent ID and `campus` |
| `name`, `type`, `size` | Display filename up to 120 characters, matching PDF/JPEG/PNG MIME type, 1–5,242,880 bytes |
| `key`, `sha256` | Server-generated object UUID and digest for retry and integrity checks |
| `createdAt` | Server timestamp |

The private object is stored at `courseFiles/{uid}/{key}`. Renaming or
changing a course code does not change the association. Archiving a course
blocks reads and transfers. Removing a file deletes the object and metadata.

### Meeting

| Field | Type / validation |
| --- | --- |
| `courseId` | Required same-owner Campus course ID |
| `title` | Nonblank string, max 160 |
| `kind` | `lecture`, `lab`, `tutorial` (`meetingKind` Dart getter) |
| `weekday` | Integer 1–7 |
| `startMinute` | Integer 0–1439 |
| `endMinute` | Integer 1–1440, greater than start |
| `timeZone` | Known IANA name |
| `validFrom`, `validUntil` | Local dates; until not before from |
| `room` | String, max 80; empty allowed |

### Habit

| Field | Type / validation |
| --- | --- |
| `title` | Nonblank string, max 160 |
| `notes` | String, max 10,000; empty allowed |
| `weekdays` | 1–7 unique integers from 1–7; Dart canonicalizes ascending |
| `reminderMinute` | Nullable integer 0–1439 |
| `timeZone` | Known IANA name |
| `startDate` | Valid local date |

Daily means all seven weekdays; selected-weekday repetition uses a subset.
Completion history and streaks are not embedded in growing arrays or writable
cached counters. A later habit-logging task should add a separately validated
date-keyed completion collection. That collection is intentionally not allowed
by v1 rules, and no completion/streak persistence is claimed here.

### Goal

The v1 goal document requires a nonblank `title` (160 characters maximum),
a nonblank `description` (10,000 maximum), a calendar `targetDate`
(`YYYY-MM-DD`) and `milestones`. The mode must be `personal`.

Milestones use the same ordered map as Personal task checklists. The `order`
array names each key in `items` exactly once. Each of up to eight entries
contains a trimmed title and an explicit boolean `completed`. IDs are local
to the goal. No separate parent link or completion aggregate is written.
The client rejects stale edits by comparing the last read `updatedAt` during
the transaction. See [Personal goals](../personal-goals.md).

### Project

A Personal project has a required nonblank `title` of up to 160 characters.
The common `archived` flag controls availability. Membership lives on each
task. Assigning a new project requires an active target. An existing link to
an archived project may remain during ordinary edits or be removed. Project
renames preserve IDs. Counts and overdue labels are derived from active tasks.
See [Personal projects](../personal-projects.md).

### Quick note

A note requires a nonblank `body` of up to 10,000 characters and a `taskId`
that is either null or the ID of an active Personal task under this owner.
Archiving the task preserves existing notes. Clear or replace an unavailable
link before saving an edit. See [Personal quick notes](../personal-quick-notes.md).

### Routine

Each Personal routine has a nonblank `title` up to 160 characters, a `type`
of `morning`, `evening` or `custom`, and an ordered `steps` checklist with
one to eight items. Each item has a stable ID, title and boolean completion
flag. The flags apply only to `progressDate`, a valid YYYY-MM-DD profile
date. A new day starts unchecked without a background write. The first
update on that day stores the new date and current checks atomically.
See [Personal routines](../personal-routines.md).

### Focus session

| Field | Type / validation |
| --- | --- |
| `startedAt`, `endedAt` | Required instants, end after start |
| `durationSeconds` | Integer 1–86,400; actual active time no greater than elapsed time |
| `taskId` | Nullable same-owner, same-mode task ID |
| `courseId` | Nullable same-owner Campus course ID |
| `studySessionId` | Optional Campus calendar ID for a study session whose source matches `courseId` |

Task and course links are mutually exclusive. Study runs include both the
course ID and plan ID. Pauses may make active duration shorter than elapsed
time. Only completed sessions belong here. Running and paused timers stay
on the device. Retries reuse the same receipt ID to avoid double counting.

### Calendar event

| Field | Type / validation |
| --- | --- |
| `title` | Nonblank string, max 160 |
| `notes` | String, max 10,000; empty allowed |
| `startsAt`, `endsAt` | Required timed interval |
| `timeZone` | Known IANA name for editing/display intent |
| `sourceType` | Nullable `task`, `course`, `meeting`, `habit` |
| `sourceId` | Nullable stable ID; set if and only if sourceType is set |
| `eventType` | Optional `exam` or `studySession` |
| `durationMinutes` | Required for either event type, positive integer equal to the exact elapsed interval in minutes. Study sessions allow 1–180. |
| `location` | Exam only, nonblank string up to 160 characters |

[Course exams](../course-exams.md) include all three fields.
[Study sessions](../study-sessions.md) omit location. Generic events omit
all three. Both typed events require Campus mode, `sourceType` of `course`
and an active same-owner course ID in `sourceId`. Rules keep the event type
and course link fixed on update.

This is an explicit timed event/time block. Both source fields null means a
standalone event. A link supplies context, not a second authoritative copy of the
source's schedule. Calendar views should derive task deadlines and recurring
meeting occurrences from their source records; do not duplicate every projection
into this collection. All-day and external-provider synchronization schemas are
future versioned work; OAuth tokens do not belong in these documents.

## Referential integrity and mode isolation

Only relative IDs are stored; full paths and Firestore `DocumentReference`
objects are rejected. The owner comes from the authenticated session, never the
link payload. Course and meeting targets require Campus mode. Habits and projects require Personal.
Task targets must match the caller document's mode. The write store reads each
target inside the write transaction. Rules use `getAfter()` to enforce the same
relationship, including parents created in the same atomic batch. A referenced
target must exist with the same `ownerId` and `mode`.

Personal tasks can change projects within the same account. Owner transfers
and in-place mode changes are disabled. To move a record between modes,
a future explicit workflow must create a new record in the destination mode and
review/rebuild its links. Mode queries always include explicit `mode` and
`archived == false` filters. `OwnerDocumentStore.list()` applies both and exposes
immutable results; a direct read also returns archived records for historical
links/details. Feature adapters must check the returned mode before displaying
an ID in a mode-specific route.

Hard deletes are blocked for all entities so they cannot leave dangling
links. Archive a record by updating `archived`; archived targets remain valid
historical links. Archiving does not automatically archive dependents. The
[FR-S22 account deletion worker](../account-deletion.md) uses the Admin SDK
to remove the full locked owner tree, including nested and archived records.
Client hard deletes remain denied.

## Queries, conversion and write usage

Profiles are fetched directly at `/users/{uid}`. Profile collection queries are
denied even when filtered to the caller's UID. Child collection queries must
target the authenticated owner's path; collection-group queries are denied.
See the [security policy and standalone emulator suite](../firestore-security.md).

```dart
final store = OwnerDocumentStore(auth: clients.auth, firestore: clients.firestore);
final draft = TaskDocument(
  metadata: store.newMetadata(),
  mode: TaskMode.personal,
  title: 'Read chapter 2',
  dueDate: '2026-12-01',
);
await store.create(DocumentCodecs.tasks, draft);
final saved = await store.read(DocumentCodecs.tasks, draft.metadata.id);
final personalTasks = await store.list(DocumentCodecs.tasks, TaskMode.personal);
```

`DocumentCodec.fromSnapshot` is the typed Firestore `withConverter` reader;
`fromFirestore` accepts a native SDK map and path identity, and `fromJson` accepts
the portable JSON representation. Encoders return detached maps/lists. The model
maps/lists are immutable. Pure encoders do not authorize writes and must not be
used as a replacement for the owner-bound store. Transactions intentionally
require connectivity: there is no queued offline mutation workflow in this phase.

The store's equality filters use Firestore index merging. The assignment
focus query for [course progress](../course-progress.md) has a collection
index on `mode`, `archived` and `taskId` for batched assignment IDs. Composite
indexes in `firestore.indexes.json` document planned sorted/range queries for
due dates, event/focus times, courses, habits and meetings. Date-only and timed
deadlines need separate queries before merging for calendar display. Calendar
overlap requires `startsAt < windowEnd` plus an `endsAt > windowStart` check;
an ordered start-time query alone is not a complete overlap algorithm.

## Validation and deployment status

See [verification](verification.md) for observed checks. Run from `TheCode/`:

```sh
flutter analyze
flutter test
firebase emulators:start --only auth,firestore --project demo-tarteeb
# In another terminal, with an Android emulator running:
flutter test integration_test/firestore_schema_test.dart -d <android-device-id> --flavor development --dart-define-from-file=config/emulator.json
```

The integration test refuses live mode, creates synthetic users in the Auth
emulator, exercises owner store and raw SDK writes, and deletes its Auth users.
Firestore fixtures disappear when the non-exporting emulator suite stops.

**The schema rules/indexes are local and emulator-tested; they have not been
deployed to either live project by this task.** The previously deployed deny-all
baseline remains active. The separate security-rules rollout should review the
policy and deploy to development before production. No app UI repository has
been switched from in-memory data to Firestore by this work.

References: [field validation](https://firebase.google.com/docs/firestore/security/rules-fields),
[ownership and getAfter](https://firebase.google.com/docs/firestore/security/rules-conditions),
[query authorization](https://firebase.google.com/docs/firestore/security/rules-query),
[emulator rule testing](https://firebase.google.com/docs/firestore/security/test-rules-emulator),
[timezone database](https://pub.dev/packages/timezone).
