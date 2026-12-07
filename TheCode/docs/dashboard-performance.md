# Dashboard performance — Milestone 3

Measured on 2026-12-08 using the available Android emulator. The controlled
profile run meets the cached-dashboard target for both modes. These measurements
are a dashboard benchmark, not a claim about production network latency or
physical mid-range phone performance.

## Measurement boundary and results

Target: `Medium_Phone_API_37.0`, Android API 37, x86_64, 2 emulator CPU cores,
2,048 MB RAM, 1080 × 2400 at 420 dpi, SwiftShader software rendering. Flutter
profile mode; Firebase emulators and other test suites were not running during
the recorded profile runs. One successful baseline run and one successful
optimized run are retained as raw numeric reports under `docs/performance/`.

The fixture has 1,000 tasks and 1,000 linked events **per mode**, with a 900 ms
asynchronous repository delay. It uses the real app routes, widgets, calculators,
and the same cache implementation as production composition. It contains no real
accounts or content and does not contact Firebase. Fixture creation, timezone
initialization and simulated authentication happen before the clock starts.

Cold Campus means the first dashboard mount with no dashboard cache; cold
Personal means the first selection of that mode. Warm means switching back to
an already loaded mode. Readiness ends after summary widgets have been laid out;
mode-switch timings also include settling navigation animations. OS process
launch, native splash, Firebase initialization and authentication restoration
are outside this measurement. A fresh process still needs server-confirmed
authentication and data; no persistent offline dashboard cache was added.

| Metric | Baseline | Optimized |
| --- | ---: | ---: |
| Cold Campus dashboard | 1,732 ms | 1,091 ms |
| Cold Personal dashboard | 20,380 ms | 1,170 ms |
| Cached/warm Campus dashboard | 1,799 ms | **666 ms** |
| Cached/warm Personal dashboard | 7,960 ms | **682 ms** |
| Repository reads across four mode visits | 4 | 2 |
| Activity cards initially built in the full list | 1,000 | 2 |
| Average scroll frame build time | 66.336 ms | 0.596 ms |
| 90th percentile scroll frame build time | 111.234 ms | 1.170 ms |
| Worst scroll frame build time | 3,625.312 ms | 4.369 ms |
| Average scroll raster time | 36.522 ms | 15.581 ms |

The optimized delayed-load check holds Refresh unresolved, taps the real task
navigation button, and asserts that the task route opens **before** completing
the read. It completed in **340 ms**. Hit-test misses are fatal. The test asserts
both warm dashboards are below 3,000 ms, only two initial repository reads occur,
and fewer than 30 activity cards are built. It records five scrolling flings with
`watchPerformance`. Software rendering still has raster outliers; the report
does not establish a universal 60 fps guarantee. Host load and emulator graphics
make single-run frame timings noisy.

## Implementation and freshness

- Dashboard snapshots are held only in memory, at most one complete snapshot per
  mode for the current login. Reuse lasts 60 seconds from successful completion;
  mode switches do not extend it. The UI says “Saved dashboard · Refresh for
  latest changes.” Concurrent reads of the same mode share the pending request.
- Explicit Refresh/Retry and app resume bypass the cache. Acknowledged planning
  mutations change the mode revision, bypassing old and in-flight snapshots.
  A failed/partial refresh does not fall back to old data. Existing safe errors
  and retry feedback remain in use.
- Logout immediately revokes access, and provider disposal clears the snapshots.
  Late results, owner mismatches, and invalidated reads cannot populate a newer
  cache. Logging back into the same UID creates a new session and cache.
- Full activity/course lists and Personal daily tasks, overdue tasks, events and
  habits use lazy sliver delegates. Summary cards and section headings keep their
  existing layout. The task-list screen already used a lazy list.
- Calendar source lookups use maps/sets rather than repeated scans; recurring
  date windows are reused per timezone within a calculation. Personal daily
  projection watches the effective timezone rather than unrelated settings.
  The minute clock recalculates projections without additional repository reads.
- `OwnerDocumentStore.list` requests at most 100 documents per server query,
  ordered by document ID, and continues with `startAfter`. All pages are combined
  before publishing, preserving complete counts and lists. There is no silent
  first-page truncation or offset paging. The event loop is yielded between
  pages, the session is checked around each page, and one 20-second deadline
  covers the read. Failure rejects the complete result.

Paging bounds each response and decode burst; it does **not** reduce total billed
documents or make pages/collections a transactional snapshot. Very large accounts
may need server-side aggregate counters or a separate visible-list pagination
contract later. The emulator paging integration test seeds 253 documents and
checks all 251 active Campus records across three pages, excluding the archived
and Personal records, then checks revocation. Emulator tests do not validate
production index availability. The new mode/archived composite definitions in
`firestore.indexes.json` must be deployed through the normal release process;
no live Firebase configuration was changed by this task.

## Reproduce and recover

Final verification on 2026-12-08: `flutter analyze --no-pub` reported no issues;
all **606 unit/widget tests passed**. The profile benchmark and the Android
Auth/Firestore emulator paging integration test passed. Cache tests cover
expiry, coalesced reads, revisions, refresh failure, synchronous adapter failure,
owner mismatch, revocation and late completion. Paging tests cover empty/exact
page boundaries, immutable complete results, late-page failure and timeout.
Widget checks scroll to offscreen rows and exercise both themes at 3× text size.

Run from `TheCode/`, with an Android emulator available, sequentially:

```powershell
flutter drive --profile --no-dds --driver=test_driver/performance_driver.dart --target=integration_test/dashboard_performance_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/development.json --no-pub

& ./test/firestore_rules/node_modules/.bin/firebase.cmd emulators:exec --project demo-tarteeb --only 'auth,firestore' 'flutter test integration_test/paged_queries_test.dart -d emulator-5554 --flavor development --dart-define-from-file=config/emulator.json --no-pub --reporter expanded'

flutter analyze --no-pub
flutter test --no-pub --concurrency=1 --reporter expanded
```

The profile driver writes numeric results to
`build/performance/dashboard_performance.json`. `--no-dds` is required for the
on-device integration timeline connection. `PERF_OPTIMIZED=false` disables the
benchmark's cache wrapper for investigation; it does not restore the old eager
widgets or old calculator, so it is not equivalent to the saved baseline.
Keep builds, emulator tests and the full unit suite sequential on this host.

On an expired cache or failed refresh, reconnect and choose Retry. No partial
total is presented. A missing-index error requires publishing the checked-in
indexes and waiting until they are ready; retry afterward. Logout/login clears
all dashboard snapshots. Existing authentication and write-reconciliation
recovery remains documented in [repository conventions](repository-conventions.md)
and [privacy-safe diagnostics](privacy-safe-diagnostics.md).

The measurement approach follows Flutter's
[integration performance profiling guide](https://docs.flutter.dev/cookbook/testing/integration/profiling);
the Firestore query uses
[document cursor pagination](https://firebase.google.com/docs/firestore/query-data/query-cursors).
