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
| Get/list supported child collections | Allowed under the caller's UID | Denied |
| Create/update a profile or child | Allowed with valid schema and server audit timestamps | Denied |
| Hard delete | Denied; child records use `archived` | Denied |
| Collection-group queries, unknown/root/nested collections | Denied | Denied |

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

## Verified coverage

The FR-P12 emulator run passed **95 tests**. Repeat checks cover Personal
deadlines, duplicate dates, retained history, consecutive completions and
full tasks with project links, tags and checklists. Coverage includes owner-only
Personal routines, valid types, ordered steps and local progress dates.
Quick notes require Personal mode and a nonblank body. A linked note can
only be saved against an active Personal task in the owner's account.
Project coverage includes valid task links, archived and cross-owner destinations, and
assignment of tasks with full checklists, tags and completion timestamps.

- All supported entity types allow owner reads, creates and updates. Owners can
  query and archive child records. Client hard deletion is denied.
- Both directions, Alice to Bob and Bob to Alice: get/list/create/update/full
  overwrite/delete denied, including valid payloads at fresh foreign paths.
- Signed-out get/list/create/update/overwrite/delete denied for every type.
- Ownership spoofing, transfer and removal denied.
- Profile enumeration, collection-group queries and misleading owner filters
  denied; unrecognized paths and custom admin-claim bypasses denied.
- Mixed-owner batches fail atomically. Own transactions succeed; a foreign read
  prevents the transaction from committing.
- Foreign/missing/wrong-mode links, mode changes, forged audit fields, unknown
  privileged fields and schema-version changes denied. An atomic own parent/child
  create succeeds.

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

These changes implement and test the local policy. No live rules were deployed
or live records accessed by this task. The previously deployed deny-all baseline
remains in place; live rollout is a separate operation.

References: [official rules unit testing](https://firebase.google.com/docs/rules/unit-tests)
and [query authorization](https://firebase.google.com/docs/firestore/security/rules-query).
