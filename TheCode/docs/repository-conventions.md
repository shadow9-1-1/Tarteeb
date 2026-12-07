# Repository, loading and error conventions

For development logging, runtime error surfaces and the recovery matrix, see
[privacy-safe diagnostics](privacy-safe-diagnostics.md). Pass only reviewed
event/failure enums to diagnostics; never log a record, exception or stack.

The planning layer exposes a `ProfileRepository` and typed `ModeRepository<T>`
contracts for tasks, courses, meetings, habits, focus sessions and calendar events.
`PlanningRepositories` groups one authenticated owner's adapters. The existing
task-screen `TaskRepository` remains a separate session-only demo adapter.

## Repository boundary

- `fetch` returns null for a missing or wrong-mode item. Empty lists are successful
  empty results. A failed read throws `RepositoryFailure`, never an empty result.
- List results are immutable and exclude archived records. Direct item reads
  include archives for history. Profiles have no collection-list operation.
- Adapters capture the authenticated owner. Callers cannot supply a destination
  owner or arbitrary path; Firestore rules still authorize every request.
- Mutations return `WriteAcknowledgement(documentId)` only after the transaction
  commits. Fetch separately for resolved server audit times. A follow-up read
  failure cannot change an already acknowledged write into a failed write.
- Retain the draft ID from `newMetadata()` across retries. Never generate another
  ID just because a save response was lost. Duplicate creates are conflicts;
  inspect the existing record to reconcile an uncertain result.
- Hard deletes remain unavailable. Archive through a validated update.

Schema models now live under `planning/domain/`, shared by contracts, application
providers and adapters. The old `data/planning_document.dart` import forwards to
them for compatibility. Firestore snapshots, timestamps and converters stay in
`data/`. The only external domain dependency is the deterministic IANA timezone
library used for existing model validation; architecture checks still reject UI,
state-management and backend SDK dependencies in domain code.

## Freshness and offline behavior

Storage adapters require server reads. The dashboard composition may reuse a
complete server-confirmed snapshot in session memory for at most 60 seconds,
with explicit saved-data feedback. Refresh/resume bypass it, acknowledged
mutations invalidate it, and logout revokes and clears it. It never provides a
fallback after a failed read or bypasses authentication; see
[dashboard performance](dashboard-performance.md).

List adapters use document-ID cursor pages of at most 100 records, preserving
complete totals. One 20-second deadline covers all pages. A page failure rejects
the whole read; each page rechecks the login and yields to the event loop before
the next request. The pagination does not reduce total billed document reads,
and separate pages/collections are not a transactional snapshot.

The underlying policy requires server reads. `OwnerDocumentStore` uses
`GetOptions(source: Source.server)` and rejects snapshots with cached or pending
write metadata. It does not silently present an offline cache as current server
data. Reads have a 20-second repository deadline; unavailable service and timeout
produce retryable feedback. No connectivity package guesses whether a request
will work: operation results determine the feedback.

Writes use Firestore transactions with a 20-second SDK timeout and up to three
SDK transaction attempts. The callback has no UI effects. Transactions require
connectivity; there is no app-level offline write queue or automatic replay.
We do not wrap writes in `Future.timeout`, which cannot cancel the underlying
operation. Network/timeout/unknown SDK failures during writes are conservatively
marked `writeMayHaveCommitted`: the UI asks the user to check the record before
trying again and does not claim success or definite rejection.

## Riverpod conventions

`planning_providers.dart` exports `profileProvider` and the `planningTasks`,
`courses`, `meetings`, `habits`, `focusSessions`, `calendarEvents` provider groups.
Each mode group has `repository`, `list(mode)`, `item((mode, id))`, and
`mutations(mode)` providers. Read providers dispose when unused and have automatic
Riverpod retry disabled. The existing task/Campus/Personal readers use the same
error normalization and explicit retry policy.

| State | Meaning and UI behavior |
| --- | --- |
| `AsyncLoading` | Show a labeled loader; disable the active save control |
| `AsyncData([])` / item null | Show an empty or missing-record state |
| `AsyncError` | Show safe feedback; never exception text or a stack trace |
| Mutation `AsyncData(null)` | Idle, no successful write claimed |
| Mutation `AsyncData(receipt)` | The write was acknowledged by the server |

Reads use `skipLoadingOnRefresh: false` and keep error states distinct from old
data. Explicit retry invalidates only the failed provider/owner/mode. Do not show
previous data through `value` or `asData` while labeling it current during an
error. A future cache UX must identify stale content explicitly.

Mutation controllers reject duplicate submissions while pending, clear old
receipts before another write, retain failures as `AsyncError`, and return null
on failure. They never automatically retry writes. Only an acknowledged result
invalidates the matching mode list and item (or profile). A failed refresh is
rendered by that read provider, while the mutation receipt remains successful.
Dispose the form's state when its route goes away; persist user records through
repositories, not provider persistence.

At bootstrap, Firebase-backed repository providers follow `authStateChanges()`.
Account replacement rebuilds repositories and dependent providers. Outstanding
results from an old mutation generation are ignored, and the store checks the
session before and after operations. No old-owner success is shown in a new
session. Provider dependency errors are unwrapped and safely classified.

```dart
final tasks = ref.watch(planningTasks.list(TaskMode.campus));
final saving = ref.watch(planningTasks.mutations(TaskMode.campus));
// Retain `draft` (including its ID) in form state until confirmed/reconciled.
final receipt = await ref.read(
  planningTasks.mutations(TaskMode.campus).notifier,
).create(draft);
if (receipt != null && context.mounted) {
  // Now show success or close the editor.
}
```

## User-visible failures

`RepositoryError` renders an accessible `AppErrorBanner`. Network and timeout
reads offer Retry; permission, authentication, missing-data, conflict and invalid
data errors explain the next step without offering a futile network retry. An
unknown read failure uses a generic message and permits manual retry. Retry
never signs in a user or bypasses access gates.

The existing task list/editor/detail, Campus, Personal and planner screens use
this common feedback. Editors retain drafts after a failed save; pending controls
are disabled and success messages wait for the repository Future. Task status
chips retain their prior value until the write is accepted. The current demo
screens continue to state that changes last only until restart: accepting an
in-memory mutation is not a promise of durable server storage.

Local settings retain their separate SharedPreferences contract. Its awaited
writes are device preferences, not server acknowledgements or critical records.

## Verification

Verified on 2026-11-30 (Africa/Cairo), Flutter 3.47.6 / Dart 3.13.5:

- **162 unit/widget tests passed**, including 19 new repository/feedback tests.
- **8 Android integration tests passed** on `Medium_Phone_API_37.0` against
  local Firebase Auth/Firestore emulators, including unavailable reads/writes,
  acknowledged server commits and the existing ownership/schema cases.
- `flutter analyze` reported no issues; formatting and `git diff --check` passed.

Run `flutter analyze` and `flutter test`. Tests cover all seven repository types,
immutable results, null versus failure, SDK error sanitization, pending writes,
duplicate submissions, lost acknowledgements, explicit retry transitions,
refresh failures after save, account changes and signed-out providers. Widget
tests verify connection feedback, drafts, unchanged pending status and no early
success messages.

For native Firebase verification, launch an Android emulator, then run from
`TheCode/`:

```sh
firebase emulators:exec --project demo-tarteeb --only auth,firestore "flutter test integration_test/firestore_schema_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

The integration suite refuses live Firebase mode. Its repository scenario primes
the native cache and disables the SDK network to verify that reads fail rather
than return cached data. A second client uses an unreachable local Firestore
endpoint (port 65530, which must be unused) to verify write failure. The reachable
client then checks the draft is absent, saves it, and verifies the acknowledgement
and resolved server timestamps. Existing ownership and schema tests run alongside
it. No live rules or data are changed.

During native verification, `disableNetwork()` blocked normal reads but still
allowed transaction RPCs to reach the emulator. An independent emulator REST
read confirmed that such a successful transaction was already committed. For
this reason, the unavailable-write test uses a separate unreachable endpoint;
SDK network pausing alone is not treated as proof of an offline transaction.

References: [Firestore transactions](https://firebase.google.com/docs/firestore/manage-data/transactions),
[offline cache metadata](https://firebase.google.com/docs/firestore/manage-data/enable-offline),
[Riverpod retry policy](https://riverpod.dev/docs/concepts2/retry).
