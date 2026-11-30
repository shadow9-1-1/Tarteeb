# Schema and converter verification

Date: 2026-11-30 (Africa/Cairo). Flutter 3.47.6 / Dart 3.13.5 on Windows.

Final regression checks: **125 unit/widget tests passed**; `flutter analyze`
reported no issues. Dart formatting and `git diff --check` passed.

## Serialization and validation

The targeted converter and architecture run passed **30 tests**. It covers all
seven entity types and both shared modes, Firestore Timestamp and portable JSON
round trips, microsecond precision, offset-to-UTC normalization, pending server
timestamps, required/unknown fields, schema versions, owner/path matching,
immutable lists/maps, enums, numeric bounds, leap dates, meeting/habit schedules,
IANA zones, time ordering, mutually exclusive fields and mode-specific links.
Every record in `examples.json` is decoded and round-tripped by the tests.

## Authenticated write and security tests

The subsequent [dedicated security suite](../firestore-security.md) adds 43
device-free emulator tests and CI coverage, including symmetric cross-owner and
complete signed-out operation checks. The Android results below record the
schema task's native SDK verification.

Command, with Firebase Auth/Firestore emulators running for `demo-tarteeb`:

```sh
flutter test integration_test/firestore_schema_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json
```

Result: **7 integration tests passed** on `Medium_Phone_API_37.0`.
The cross-owner test was also rerun successfully with `--name=cross-owner` after
adding explicit attempts to create brand-new foreign-owner documents, in addition
to overwriting populated foreign records. The local emulator suite and Android
emulator were stopped after verification.

| Scenario | Verified behavior |
| --- | --- |
| Timezone rules budget | America, Asia, UTC and alias names pass valid meeting updates |
| Owner writes | All seven types create/read/update; server audit times and original creation time are preserved; duplicate creates are rejected |
| Cross-owner access | Populated foreign documents reject reads, creates/overwrites, updates and deletes; owner spoofing and root/unknown collection writes are rejected |
| Signed-out/stale session | Every collection rejects unauthenticated writes/reads; a store bound to another signed-in account rejects use |
| Invalid data | Rules reject unknown fields, schema changes, forged audit times, invalid enums/dates/numbers, hard deletes and mode changes |
| Referential integrity | Missing, foreign-owner and wrong-mode links fail; an atomic parent/child create succeeds using `getAfter()` |
| Query/archive behavior | Campus/Personal query results are isolated; archived tasks leave active lists but remain valid historical link targets |

These tests use the real Android Firebase SDK and Auth emulator, including raw
SDK requests that bypass the Dart write layer. They refuse live Firebase mode.
The two fictional Auth accounts are removed in teardown. Firestore fixtures are
ephemeral emulator data, not live project data.

Two issues discovered during verification were fixed and rerun:

- The flat IANA allowlist exceeded Firestore's 1,000-expression limit. Generated
  rules now short-circuit by region; the largest region and aliases are tested.
- Throwing deliberate validation errors inside a FlutterFire transaction could
  race native error handling and surface as `cloud_firestore/unknown`. The store
  now returns a rejection without queuing writes, then throws it outside the
  transaction. Duplicate/mode/link rejections are verified as `StateError`.

## Scope and deployment

No live Firestore rules/indexes were deployed, and no live user data was written.
Both live projects retain the previous deny-all baseline. UI repositories remain
in memory; the new store is ready for authenticated feature adapters. Physical
device testing, recurrence expansion/DST scheduling, account deletion cascades and
the separate live security-policy rollout are outside this schema task.
