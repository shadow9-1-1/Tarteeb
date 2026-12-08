# FR-S09: Extended task fields

The shared Campus and Personal task form supports description, category, tags,
start/end date and time, and estimated effort. Saved values appear on task details
and return when editing, changing modes, or reloading an authenticated account.
The in-memory demo retains changes only for its current session.

Description uses the existing `notes` storage field, so existing descriptions
remain available without migration. Category, tags and `estimatedMinutes` also
use the existing Firestore schema. `TaskAttributes` validates and owns an immutable
snapshot, and `TaskDocument.toDomain` restores these attributes into the shared
task model. The existing interval inputs preserve exact timestamps when unchanged.
The reusable `TaskAttributeFields` form is shared by both modes.

| Field | Validation and behavior |
| --- | --- |
| Description | Optional, up to 10,000 characters; surrounding whitespace trimmed |
| Category | Optional, up to 80 characters; blank clears it |
| Tags | Up to 10 distinct, nonblank tags, each up to 32 characters after trimming; comparisons are case-sensitive |
| Start/end | Both endpoints required when scheduling; valid device-local dates and 24-hour times; end must follow start; stored as UTC instants |
| Estimated effort | Optional whole number of minutes from 1 to 1,440; blank clears it; independent of scheduled duration |

Each tag has its own input, so commas, spaces and Unicode characters remain part
of the tag. Add/remove actions preserve the remaining rows. Remove empty tags
before saving. Leaving all four schedule inputs blank clears the interval. Past
dates and overnight intervals are allowed; invalid or partial intervals are rejected.

Validation errors appear inline and the form scrolls to the first invalid field.
Pending saves disable fields and repeated submission. Failure preserves the draft
and offers explicit retry; leaving a changed form requires discarding or keeping
the draft. Clearing optional fields is an explicit persisted edit. Status,
checklist and planner schedule updates retain attributes.

`FirebaseTaskRepository` reads and writes beneath `users/{authenticated uid}`.
Mode and ownership remain immutable during editing. Transactions patch editable
fields while retaining course links, archival state and other planning metadata.
The server validates the existing schema and rejects foreign-owner access. No
schema/rules deployment or live data changes are part of this implementation.

## Automated verification

Verified on 2026-12-08: static analysis, formatting and diff checks passed.
Across the focused and regression runs, 90 distinct unit/widget tests passed,
including 10 new extended-field tests. The Android Auth/Firestore emulator
integration scenario passed for both modes. Initial widget test scroll-timing
failures were corrected and those scenarios rerun successfully. No live project
was used; the manual scenario below has not been executed separately.

Run from `TheCode/`:

```powershell
flutter analyze
flutter test test/features/shared/tasks test/app/task_attributes_test.dart test/app/task_flow_test.dart test/app/task_validation_test.dart test/features/shared/planning/data/document_codec_test.dart
```

Focused tests cover bounds and malformed input, immutable tags, codec restoration,
mode separation, preservation during other task operations, pending/failed saves,
retry, clearing values, tag row removal/re-addition, draft cancellation and narrow
layouts with large text in both themes.

Start an Android emulator and run:

```powershell
./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --only auth,firestore --project demo-tarteeb "flutter test integration_test/task_attributes_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

The integration scenario rejects live Firebase configuration. It creates tasks
through the real UI in both modes, checks all fields in Firestore, recreates the
app, edits and clears fields, verifies status/schedule updates preserve attributes,
and checks wrong-mode and second-owner access. Fictional Auth accounts are deleted
on teardown; document fixtures remain only in the disposable emulator.

## Manual verification scenario

1. Sign into the development app using Auth/Firestore emulators. In Campus, open
   **New task**. Enter a title, description, category, two tags (including a comma
   or Unicode text), a start/end interval and an estimate of 45 minutes. Save.
2. Open the task detail and verify every value. Edit it, navigate back without
   saving a change and verify **Keep editing**/**Discard changes**. Restart the
   app and verify all saved values return.
3. Change the category and estimate, remove the first tag, then add another.
   Save and reload. Verify the remaining tag was not replaced or duplicated.
4. Repeat creation in Personal. Verify the Campus task is absent from its list
   and opening its ID in a Personal detail URL reports **Task not found**.
5. Try a blank tag, a duplicate tag, an 81-character category, an estimate of 0,
   1.5 or 1441, and a partial/reversed interval. Verify inline errors and no write.
   Correct the fields and save successfully.
6. Disconnect networking before saving an edit. Verify the pending state disables
   inputs; after failure, the draft remains. Reconnect and retry. Confirm the
   saved values and switch modes while retaining the same account.
7. Clear description/category/estimate, remove all tags and clear all four time
   inputs. Save and restart; verify they remain empty. Check another account
   cannot see the task. Check both themes and large text on a narrow screen.

This manual scenario is supplied for execution, separately from automated checks.
