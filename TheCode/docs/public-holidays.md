# FR-I05 public holidays

In either workspace, open **Calendar → Public holidays**, enter a two-letter
country code and year, and choose **Show holidays**. Provider dates appear in
chronological order with nationwide or regional scope. **Create task** works
while loading and after failure. Holiday lookups never read or write tasks,
change schedules, or require account data.

## Documented REST contract

Provider: Nager.Date / Nager.Holidays, [v4 API documentation](https://nagerholidays.com/api)
and [official repository](https://github.com/nager/Nager.Date).

The provider's v4 route and consumed response fields were checked against its
official documentation again on 2026-12-04. Robustness tests mock transport;
they never depend on the public service being reachable or returning fixed counts.

```text
GET https://date.nager.at/api/v4/Holidays/{CountryCode}/{Year}
Example: https://date.nager.at/api/v4/Holidays/US/2026
```

The established `date.nager.at` HTTPS host serves the documented v4 schema.
The newer `nagerholidays.com` API host returned HTTP 403 from this development
environment, so the app uses the working established host directly. It does not
depend on the v3 API, whose published end-of-life is January 31, 2027.

Requests have no API key or credentials. Only country/year is sent. The app
accepts normalized ISO-style two-letter codes and years **1900–2100**; actual
country/year availability is determined by the provider. Examples include EG,
US, GB and DE. An unsupported code such as ZZ receives the same safe fallback
as any unavailable response. Provider coverage is not a guarantee of all local
or religious holidays. A country code is not inferred from account identity.

HTTP 200 must contain a UTF-8 JSON array. Required consumed fields:

| Field | Validation and use |
| --- | --- |
| `date` | Real `YYYY-MM-DD` date in the requested year; displayed literally without timezone conversion |
| `name` | Nonempty holiday name |
| `countryCode` | Must match the requested country |
| `nationalHoliday` | Boolean; shown as nationwide or regional |
| `subdivisionCodes` | Null or string array; regional records need nonempty country-prefixed subdivision codes |
| `holidayTypes` | Nonempty string array; only entries containing `Public` are displayed |

Unknown extra fields are ignored. Invalid JSON, wrong types, missing required
fields, impossible dates or mixed countries/years reject the entire response.
Exact duplicates are removed; different same-day regional entries remain.
Sorting uses date, name, nationwide-before-regional, then sorted subdivision
codes, so the same response always produces the same display.

The [provider terms](https://nagerholidays.com/legal/termsofservice) allow private
or nonprofit projects; commercial use requires active sponsorship. They prohibit
operating a holiday portal with the data and do not guarantee availability or
accuracy. This course project's integration displays planning information and
labels its source. Review these terms again before commercial deployment.

## Failure and state behavior

`HolidayService` is injected at bootstrap; `NagerHolidayService` accepts a client
factory, clock and deadline for deterministic testing. It uses the cross-platform
`http` client with an **8-second total response deadline** and closes each request
client in `finally`. HTTP errors, timeout, connection/offline errors, bad encoding,
JSON and schema errors all return a typed fallback. No automatic retry loop runs.

The service retains at most 12 validated country/year snapshots in session
memory, evicting the oldest successful refresh. Every requested refresh attempts
HTTPS. On failure it returns only that exact key's last success, labeled as saved
and potentially out of date, with its original UTC retrieval time. No cached
match yields an explicit unavailable result with no dates. A valid empty array
is a successful empty response, distinct from an unavailable response.

This data is public and deterministic by country/year, so it is not persisted
under a user or written into Firestore. Cache and form choices do not promise
restoration after app restart; restart without connectivity shows unavailable.
No fabricated or estimated holiday dates are used as fallback.

Independent query providers prevent a slow earlier country/year from replacing
the current selection. Repeated pending submits share one request. Form errors
stay inline; results retain the submitted country/year label while the form is
edited. Retry targets the displayed query. Calendar errors do not hide the
holiday form, and holiday errors do not gate the calendar or task providers.

Task save behavior remains the existing repository contract: the demo accepts
session-only tasks offline; Firebase saves still require server acknowledgment.
An outage of the holiday service does not disable either task form. This feature
does not add durable offline task storage.

## Automated verification

From `TheCode/`:

```sh
flutter analyze --no-pub
flutter test --no-pub test/features/shared/holidays test/app/holiday_task_flow_test.dart test/features/shared/calendar test/app/calendar_navigation_test.dart test/architecture/dependency_rules_test.dart
dart run tool/check_holidays.dart US 2026
dart run tool/check_holidays.dart EG 2026
flutter build web --no-pub --dart-define-from-file=config/production.json
```

Unit tests exercise the actual adapter with controlled HTTP, including real
deadline expiration, late responses, bad JSON/schema, status errors, query/cache
isolation, cache eviction, duplicate requests, valid empty arrays and leap days.
Widget tests exercise validation, loading, selection changes, stale responses,
cached freshness, retries, disposal and a narrow layout at 2× text size.
App-flow tests run the real router, holiday service, forms and task actions with
fake HTTP and in-memory task storage for both modes. Each starts with a dated
local task and an other-mode sentinel. They verify calendar visibility, create
a second task, open/edit/complete the original, preserve its notes/deadline and
leave the other mode unchanged. The HTTP call count must not increase during
task reads/writes. Loading remains unresolved throughout these operations;
the timeout case expires a real unresolved request through the adapter deadline.

### Holiday robustness acceptance matrix

Run the focused suite without network access:

```sh
flutter test --no-pub test/features/shared/holidays test/app/holiday_task_flow_test.dart --reporter expanded
```

| Response/scenario | Holiday behavior | Planner acceptance |
| --- | --- | --- |
| Valid HTTP 200 | Parsed dates, provider attribution and UTC retrieval time | Existing calendar task remains visible; create/edit/complete work |
| Malformed JSON or mixed-country schema | Reject the whole response, including otherwise valid rows | Same operations work, both with and without a saved snapshot |
| Response deadline expires | Close request client; exact-query cache or unavailable | No wait on holiday completion before task operations |
| No network / client connection exception | Exact-query cache or unavailable; no automatic HTTP retry loop | Local tasks remain readable and editable |
| HTTP 503 | Same typed fallback | Task operations work with warm and cold caches |
| HTTP 404/429, invalid UTF-8 | Same typed fallback; no cache poisoning | Adapter regression coverage; task actions use the same independent path |
| Headers arrive but body stalls/disconnects | Total-response timeout/connection fallback; close transport | Adapter regression coverage for failures after headers |
| Refresh fails days after success | Original retrieval timestamp and “may be out of date” warning | Cached holiday status does not change task availability |
| Retry succeeds later | Replace snapshot and retrieval time; remove stale warning | Planner state is preserved |
| Valid empty response then offline | Cached-empty success retains original retrieval time | Never fabricate holiday dates or imply that a cold failure means no holidays |
| New service instance starts offline | Explicit unavailable state: session cache is not disk persistence | Local task availability is independent of that cache |

Freshness checks advance an injected clock by several days. A failed refresh
must not relabel old data with the attempt time, and recovery must use the new
successful retrieval time. Cache entries remain isolated by country **and** year.
All fixtures are fictional and all failure responses are deterministic.

These checks cover **local planner availability during a holiday-service
failure**. They do not add offline Firebase writes: a Firebase task save still
needs its own server acknowledgement. Blocking only the holiday host isolates
that distinction in a connected-device manual test.

Robustness verification on **2026-12-04 (Africa/Cairo)**: **58 focused host
tests passed** (29 adapter, 24 Campus/Personal planner flows, 5 holiday UI).
The checks used mocked HTTP and local task fixtures; no live provider request
or native-device run is claimed for this regression pass. The existing
deadline, typed fallback, session cache and freshness UI satisfied these checks
without requiring a production behavior change.

The same app-flow scenarios also have a device integration entry point:

```sh
flutter test integration_test/public_holidays_test.dart -d <android-device-id> --flavor development --dart-define-from-file=config/development.json
```

No Firebase credentials are required. Device tests use controlled transport;
`tool/check_holidays.dart` separately checks live HTTPS through the actual adapter
and exits unsuccessfully if it receives a fallback.

Verification on **2026-12-04 (Africa/Cairo)**: 55 focused/related host tests passed;
`flutter analyze --no-pub` reported no issues, and the production web build
succeeded (including its Wasm dry run). The build emitted a CupertinoIcons font
asset warning; this feature uses no Cupertino icons.
Live adapter calls returned provider success: US/2026 contained 13 public entries
(starting January 1, New Year's Day); EG/2026 contained 15 (starting January 7,
Christmas Day (Orthodox)). Counts are observations, not hardcoded expectations.
An HTTPS request with an Origin header also received `Access-Control-Allow-Origin: *`.
Native device execution and the interactive scenario below are not claimed by
these host results.

## Manual verification scenario

1. Run the development app, enter the demo workspace, and open Campus Calendar.
   Expand Public holidays. Submit blank/invalid country and year fields; verify
   inline errors. Enter US and 2026, then Show holidays. Compare dates against
   the HTTPS endpoint above. Check nationwide and regional labels.
2. Repeat for EG/2026 and US/2027. Switch queries rapidly while a request is slow;
   only the submitted selection's results may appear. Change account timezone;
   holiday date strings must remain unchanged.
3. With US/2026 already loaded, block `*date.nager.at*` using browser DevTools
   Network request blocking. Show holidays again. Verify saved dates, original
   retrieval time, the stale-data warning and Retry holidays. Query a country/year
   that has not loaded: verify unavailable instead of another selection's dates.
4. Unblock the host and retry. Verify live results replace the warning. To check
   the deadline, throttle/delay the response beyond eight seconds. To check bad
   JSON, use DevTools Local Overrides to replace the response body with `{broken`.
   Both must show the same cache-or-unavailable fallback. Disable overrides after.
5. During loading and after each failure, choose Create task. Enter a title and
   save. Confirm the task appears in that mode's task list. Repeat in Personal.
   In a Firebase build, block only the holiday host so task persistence remains
   online; confirm saved tasks survive relaunch.
6. Restart the demo offline: holiday lookup should show unavailable with no saved
   dates; task creation should remain usable in session memory. Reconnect and
   retry. Check controls and messages on a narrow screen, with enlarged text,
   dark mode and a screen reader.
