# FR-S16 — Search and filter

The Search action in both workspaces opens a shared content search. The initial
mode is the current workspace; Mode can select Campus, Personal, or All. Search
matches every whitespace-separated word, case-insensitively, across titles,
notes, tags, categories, checklist text, course information and linked focus
session titles. All supplied filters combine with AND. Results have a stable
title/mode/type/ID order and include their source mode and relevant dates.

Supported persisted content: tasks (including assignments), courses, meetings,
habits, focus sessions and calendar events. Archived records are excluded.
Status and priority only apply to tasks: selecting either excludes other types.
No status or priority is invented for content that does not have those fields.

Date bounds are optional and inclusive. Task dates use the deadline, falling
back to the scheduled interval when there is no deadline. Undated content and
courses do not match a date filter. Calendar/focus intervals overlap the selected
days, with an exclusive end instant (an event ending at midnight does not occur
on the following day). Absolute timestamps use the profile time zone; date-only
deadlines retain their date. Recurring meetings and habits match an eligible
weekday within their schedule's date bounds, in the schedule's own time zone.

The reusable form keeps draft edits separate from applied filters. Apply filters
or the keyboard search action validates exact YYYY-MM-DD dates, range order and
a 200-character search limit. Invalid drafts retain the previous results.
Clear filters resets to the current workspace. Loading, empty, failure/retry,
refresh and app-resume refresh are supported; failed reads never appear as empty
or partially successful all-mode results.

Applied filters live in the search URL. Opening a result and returning, reloading
that URL, or reopening the deep link reconstructs the same query. A new search
from the workspace starts with that workspace's default filters. Filters are not
written into an account profile. Search does not mutate content: the view model
deterministically filters complete owner-scoped repository snapshots, watches
acknowledged planning revisions, and discards obsolete account responses.
The existing planning aggregate repository implements the search read contract;
Firestore continues to enforce owner access. Offline preview searches its demo
task repository. No new Firestore fields, indexes, or security rules are needed.

## Verification

Verified on 2026-12-15: all 647 unit/widget tests passed, and the Android FR-S16
integration scenario passed against local Auth/Firestore emulators. Static
analysis reported no issues. Manual verification remains a separate scenario.

Run from `TheCode`:

```powershell
flutter --no-version-check analyze --no-pub
flutter --no-version-check test --no-pub test/features/shared/search test/app/content_search_test.dart test/architecture
test/firestore_rules/node_modules/.bin/firebase emulators:exec --only auth,firestore --project demo-tarteeb "flutter --no-version-check test integration_test/content_search_test.dart --no-pub -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json"
```

Unit/provider tests cover combined filters, all content types, recurrence,
inclusive dates, midnight boundaries, invalid input, URL encoding, ownership,
late responses, refresh after writes and reconstruction in a new container.
App widget tests exercise controls, back/reload, mode-specific result navigation,
guarded sign-in links, no matches, retry and enlarged text on a narrow screen.
The Android integration scenario uses real local Auth/Firestore emulators and
the production composition, checks saved records after app recreation, updates
a stored status, and searches from a second account.

## Manual verification scenario

1. Run the emulator-configured development app and sign in. Create a high-priority
   Campus task titled “Review schema”, due December 15, 2026, In progress. Create
   a second task with a different status/priority and a Personal task with the
   same title. Add a course, meeting and habit with distinct searchable names.
2. Open Search. Enter `SCHEMA`, select In progress and High, and set both dates
   to `2026-12-15`. Apply: only the qualifying Campus task should appear.
3. Set Mode to All and apply, then Personal and apply. Check mode labels and
   open the Personal result; its task detail must be in Personal mode. Return
   with Back and confirm the applied filters remain. Reload the same URL and
   confirm the same persisted records and selected filters.
4. Clear filters. Search course and habit names with appropriate modes. Use date
   filters to check meeting/habit weekdays, date-only deadlines, an overnight
   event, and an undated task. Set a status: only tasks should remain.
5. Enter an impossible date, then a reversed range. Apply must show validation
   while keeping previous results. Search a nonexistent word, verify the empty
   state, and clear it. Edit a matching task's status and return: results update.
6. Stop Firestore and refresh. Verify loading then an error with Retry. Restart
   and retry. Sign out and enter a different account: no previous-owner content
   should appear. Repeat at enlarged text size on a narrow phone in both themes.

This is a manual scenario, not a claim that interactive verification was run.
