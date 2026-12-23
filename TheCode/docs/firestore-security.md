# Firestore security rules and emulator tests

The canonical policy is [`firestore.rules`](../firestore.rules), loaded by
`firebase.json` and the automated security suite. Authentication and the UID in
the document path establish ownership; a client-supplied `ownerId` cannot grant
access. Creates require `ownerId == request.auth.uid == uid`, and updates preserve
ownership, creation time and mode. An [account deletion request](account-deletion.md)
locks the entire owner tree until the trusted worker completes cleanup and
retires the lock. All other paths default to deny.

## Access policy

| Path or operation | Authenticated owner | Other user or signed out |
| --- | --- | --- |
| Get `/accountDeletions/{uid}` | Allowed even while locked | Denied |
| Create a deletion request | Existing profile, recent password authentication, explicit confirmation and server timestamps required | Denied |
| List, update or delete requests | Denied | Denied |
| Get `/users/{uid}` | Allowed, including a missing own profile | Denied |
| List/query `/users` | Denied, including filters for the caller's UID | Denied |
| Get/list supported direct child collections | Allowed under the caller's UID | Denied |
| Create/update a profile or direct child | Requires valid schema and server audit timestamps. Focus receipt edits can change only `archived` and `updatedAt` | Denied |
| `users/{uid}/habits/{habitId}/completions/{date}` | Get/list history. Create and toggle only under an active Personal habit with matching owner and date | Denied |
| `users/{uid}/courses/{courseId}/materials/{fileId}` | Get/list only for an active owned Campus course. Only the backend writes metadata | Denied |
| Client hard delete, collection-group queries and all other paths | Denied | Denied |

The supported child collections are `tasks`, `courses`, `courseResources`, `meetings`, `habits`, `goals`,
`projects`, `quickNotes`, `routines`, `focusSessions` and `calendarEvents`. Schema validation, immutable mode fields,
and same-owner/same-mode relative links remain enforced; see the
[schema contract](schema/firestore-schema.md). Campus and Personal belong to the
same authenticated owner, so mode filtering controls app presentation rather
than introducing another authorization identity. An owner can read both modes.

Custom client token claims such as `admin: true` do not bypass this policy.
Trusted server/Admin SDK access bypasses Firestore client rules and must be
controlled separately. No service-account credentials are needed by this suite.

## Run the automated suite

Prerequisites: Node.js 24.11.0 (the CI version), npm, and Java 21 or newer on PATH.
The lockfile pins the Firebase CLI, client SDK and official rules test library.
The first run downloads dependencies and the Firestore emulator.

From `TheCode/`:

```sh
npm ci --prefix test/firestore_rules --no-audit --no-fund
npm test --prefix test/firestore_rules
```

The command starts Firestore, runs Node's test runner serially, propagates any
failure as a nonzero exit code, and stops the emulator. No Android device, Flutter
build, Firebase login or live project configuration is required. Port 8085 must
be free; stop an existing local Firestore emulator before running this command.

The suite fixes its project ID to `demo-tarteeb-rules` and endpoint to
`127.0.0.1:8085`. It resets that emulator project's documents before each test and
seeds fictional Alice/Bob fixtures derived from `schema/examples.json` using the
test library's rules-disabled setup context. Every access assertion uses an
ordinary authenticated or unauthenticated client. Authentication is simulated
by the official test library; the existing
[Android integration tests](schema/verification.md) separately exercise the real
Firebase Auth client and owner-bound Dart store.

Expected rejected writes produce `PERMISSION_DENIED` SDK logs. These do not
indicate a failed test: assertions specifically require permission denial, and
valid owner operations must succeed. Use the final test summary and exit code.

## Privacy audit

On 2026-12-23 the local suite passed **109 rules tests**, **2 deletion worker
tests**, **1 private file integration test** and **118 targeted Flutter tests**.
The 15 collection paths comprise the two roots, the 11 direct children above
and both nested collections. The Dart codec test requires a fixture for every
`DocumentKind`. The rules suite checks that the fixture names match its test matrix.

### Owner isolation and deletion

- Signed-out users and a second authenticated user could neither read nor write
  the target's data. Tests cover both directions, filtered queries, collection
  groups, creates at unused paths, updates, overwrites and deletes. Owner
  controls verify allowed operations against populated fixtures.
- The original rules accepted edits to recorded focus durations and an atomic
  batch combining a deletion request with a new task. Both regression tests
  failed before the rule changes and passed afterward. Writes now check the
  deletion lock after all operations in the batch. Reads check the current lock.
- [Account deletion](account-deletion.md) requires recent password authentication,
  confirmation and an existing profile. Tests covered receipt immutability,
  loss of access while queued and after removal, and blocked profile recreation.
  The worker retried interrupted Auth and file removal, removed every collection
  under the selected UID including orphan descendants, and retired its lock.
  Another user's identity, documents and private file survived, including a
  file with the same course and material IDs.
- The Cloud Function requires the private bucket. The [Apps Script and Windows
  workers](account-deletion.md#rollout) process requests only when they can
  verify the project has no Storage buckets. The [course file service](course-files.md)
  derives the UID from a verified token, checks the parent and deletion lock,
  and uses a UID-specific object prefix. Direct client Storage access is denied.
  These backend checks matter because [server SDKs bypass client rules](https://firebase.google.com/docs/firestore/security/rules-query).

### Logs, local data and network credentials

- [Application diagnostics](privacy-safe-diagnostics.md) emit fixed categories and
  a boolean only in debug builds. No direct logging calls were found in the
  application Functions. The separate Apps Script worker logs aggregate
  outcomes and sanitized failures. It never logs authorization headers,
  request bodies or raw API replies. Course file errors return status codes. Queue reads
  and lock retirement now share the worker's sanitized error boundary so raw
  SDK errors cannot reach the scheduler through that path.
- The app signs out and attempts owner-specific cleanup of settings, language,
  timers and reminders. Server-confirmed reads and session checks guard the
  planning store. This audit does not establish erasure of SDK caches, files
  exported by the user, backups or other devices.
- A pattern scan of tracked text found no matching Google API keys, private
  key headers, JWTs, common provider tokens or long key/token query parameters.
  Local Firebase settings and service credentials are ignored by Git. This
  check covers the current checkout only. Firebase Android client keys are
  visible in builds. Verify application and API restrictions for each environment
  using [Firebase's key guidance](https://firebase.google.com/docs/projects/api-keys).
- Holiday requests send country and year to the fixed HTTPS endpoint without
  credentials or a body. Course transfers use an ID token in the Authorization
  header, disable redirects and use HTTPS in live builds. The HTTP emulator
  endpoint is limited to local hosts in development debug builds.

### Verification limits

Use the rules command above and the backend commands in the
[security workflow](../../.github/workflows/firestore-security.yml). Tests used
Node 24 and Java 21 locally. The Functions deployment target is Node 22.
The emulator reported expression-limit diagnostics on some denied writes.
All tested valid owner operations succeeded. The file run also emitted Node
stream listener warnings. Production rules, IAM, scheduler execution, platform
log retention and live key restrictions were outside the local checks.

## Verified coverage

Repeat checks cover Personal
deadlines, duplicate dates, retained history, consecutive completions and
full tasks with project links, tags and checklists. Coverage includes owner-only
Personal routines, valid types, ordered steps and local progress dates.
Quick notes require Personal mode and a nonblank body. A linked note can
only be saved against an active Personal task in the owner's account.
Project coverage includes valid task links, archived and cross-owner destinations, and
assignment of tasks with full checklists, tags and completion timestamps.

- Owners can query and archive direct planning records. Clients cannot
  hard-delete records, transfer ownership or remove ownership fields.
- Rules reject profile enumeration, misleading owner filters, unrecognized
  paths and attempts to override ownership with custom admin claims.
- Mixed-owner batches fail atomically. Own transactions succeed; a foreign read
  prevents the transaction from committing.
- Rules reject foreign, missing or wrong-mode links, mode changes, forged audit
  fields, unknown privileged fields and schema-version changes. Owners can
  create a parent and child in the same batch.

The [GitHub Actions workflow](../../.github/workflows/firestore-security.yml)
runs the same command on relevant pull requests, pushes to `main`/`develop`, and
manual dispatch, using Node 24.11.0 and Java 21. A
[hosted push run](https://github.com/shadow9-1-1/Tarteeb/actions/runs/46411245151)
succeeded on 2026-11-30 for commit
`5858dc5bd061082b7335a4fe3aaceb6071e170d4`, including the `npm test` step.
This result was checked during the Quality, Security and Release epic review;
it is not a run against every later commit. The local emulator command also
passed. The workflow needs no secrets and performs no deployment.

## Deployment status

These checks used local emulators. No live rules were deployed or live records
accessed. Verify the deployed policy separately before release.

References: [official rules unit testing](https://firebase.google.com/docs/rules/unit-tests)
and [query authorization](https://firebase.google.com/docs/firestore/security/rules-query).
