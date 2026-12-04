# [EPIC] Smart Planning and Integrations

## Objective

Conflict warnings, free slots, external holiday data and future external integrations.

Use this issue to coordinate related requirement issues; use the area label to
filter and the issue link list below to track work.

## Scope and implementation tasks

- [x] Link all related requirement issues after creation
- [x] Track milestone risks and coordination decisions
- [ ] Confirm integration paths and demo readiness

## Acceptance criteria

- [ ] All milestone-critical child issues meet acceptance criteria
- [ ] Related pull requests and tests linked

## Quality and verification

- [ ] Error/empty/loading states are handled wherever applicable.
- [ ] Automated tests cover meaningful behavior; manual verification is recorded for device or UI behavior.
- [ ] Run `flutter analyze` and relevant Flutter tests; attach screenshot/video for UI changes.
- [ ] No credentials or private student data are committed to the repository.

## Definition of done

Reviewed PR merged into the integration branch; acceptance criteria checked;
relevant documentation updated.

## Coordination snapshot — 2026-11-30 (Africa/Cairo)

Tracking issue: [#27](https://github.com/shadow9-1-1/Tarteeb/issues/27).
All 7 requirement children are OPEN. The epic is assigned to M2, with 1 M2 MVP
child, 4 M3 extended children and 2 Future children. No child acceptance is
signed off by this review. No pull requests were returned by the repository's
all-state PR query; reviewed PR evidence remains outstanding.

Use the [area:integrations filter](https://github.com/shadow9-1-1/Tarteeb/issues?q=is%3Aissue%20label%3Aarea%3Aintegrations).
Shared, Campus, Personal and quality dependencies have other area labels and are
linked below. Checkboxes represent accepted delivery, not a model or generic
widget existing. Record agreed milestone deferrals explicitly; Future items are
outside semester acceptance unless explicitly rescheduled.

## Requirement issue links

### M2 · Week 8 · Core & Data — required MVP

- [ ] [#92 · FR-I05 — Public holidays from a documented REST service with graceful fallback](https://github.com/shadow9-1-1/Tarteeb/issues/92)

### M3 · Week 12 · Finalize & Release — extended

- [ ] [#88 · FR-I01 — Same-mode overlap warning naming the conflicting event](https://github.com/shadow9-1-1/Tarteeb/issues/88)
- [ ] [#89 · FR-I02 — Free intervals within chosen working/study hours](https://github.com/shadow9-1-1/Tarteeb/issues/89)
- [ ] [#90 · FR-I03 — Deterministic deadline/priority/duration task ordering](https://github.com/shadow9-1-1/Tarteeb/issues/90)
- [ ] [#91 · FR-I04 — Preview and confirm suggestions before changing committed events](https://github.com/shadow9-1-1/Tarteeb/issues/91)

### Future — outside semester acceptance

- [ ] [#93 · FR-I06 — Optional Google Calendar sync after explicit OAuth consent](https://github.com/shadow9-1-1/Tarteeb/issues/93)
- [ ] [#94 · FR-I07 — Optional AI plans/task breakdowns with permission and user review](https://github.com/shadow9-1-1/Tarteeb/issues/94)

## Integration paths and remaining work

Implementation update (2026-12-04): FR-I05 now has a shared Nager.Date v4 HTTPS
adapter, validated country/year lookup in both calendars, session cache fallback,
and focused service/widget/task-flow tests. See [public holiday implementation,
live smoke evidence and manual scenario](public-holidays.md). The inventory and
coordination tables below describe the historical baseline; issue/PR acceptance
and device demo sign-off remain separate.

Inspected baseline: [dfe533d](https://github.com/shadow9-1-1/Tarteeb/commit/dfe533d0cddff4925009fd07d9f188f5a0fa0012).
Source inventory found no holiday REST adapter, scheduling/ranking service,
suggestion workflow, Google Calendar sync or AI planning integration. Existing
`FailureKind.conflict` handles repository write conflicts; it is not calendar
overlap detection. Firebase initialization is not holiday API integration.

| Area / children | Existing foundation | Remaining integration / acceptance evidence |
| --- | --- | --- |
| Holidays — #92 | Shared loading/error widgets and dependency injection are available; no holiday provider/client/cache exists | Select and document a working HTTPS provider, country/year support, endpoint/schema, terms and failure behavior. Add a testable adapter, validated date-only holiday model and independent UI state so holiday requests never gate task creation. Provider selection and live verification remain pending. |
| Overlap — #88 | `CalendarDocument` stores start/end/timezone; `calendarEvents`, `meetings` and `planningTasks` expose owner/mode-scoped records | Project all eligible scheduled intervals, expand recurring meetings, exclude the edited event itself and warn with the conflicting event's name. Let the user deliberately keep an overlap as required by #88. |
| Free slots — #89 | Calendar models and meeting local-time/term fields exist | Define working/study-hour input and relevant busy sources, clip/merge occupied intervals and return remaining intervals within the window. A fully occupied day needs a distinct no-results state; a failed read must not imply an empty calendar. |
| Task ordering — #90 | `TaskDocument` includes status, priority, due date/instant and estimated minutes; the current task UI model omits date/effort fields | Build a pure, documented ranking service over validated pending tasks, with explicit missing-value, date-only and stable tie-break rules. Same inputs, including any reference time, must give the same order. |
| Confirmation — #91 | `showAppConfirmationSheet` returns true only on explicit confirmation; repository mutations return acknowledgements | Build a preview of proposed changes, leave committed events untouched on cancel/dismiss, and save only the confirmed proposal through authenticated repositories. Handle stale previews, pending saves and uncertain write outcomes. A generic confirmation sheet alone does not satisfy #91. |
| Google Calendar / AI — #93–#94 | Schema v1 has no external-sync metadata/token storage or AI adapter | Keep Future scope. Before implementation document OAuth consent/disconnect/revocation for #93; for #94 obtain explicit permission before sending user data and show output for review before creating tasks. Provider selection, permissions and feasibility are unresolved. |

Foundation dependencies:
[schema #14](https://github.com/shadow9-1-1/Tarteeb/issues/14),
[security #15](https://github.com/shadow9-1-1/Tarteeb/issues/15),
[repository conventions #17](https://github.com/shadow9-1-1/Tarteeb/issues/17), and
[shared widgets #7](https://github.com/shadow9-1-1/Tarteeb/issues/7).
Coordinate with [Shared Platform #24](https://github.com/shadow9-1-1/Tarteeb/issues/24)
for [authentication #30](https://github.com/shadow9-1-1/Tarteeb/issues/30),
[extended task fields #37](https://github.com/shadow9-1-1/Tarteeb/issues/37),
[calendar #40](https://github.com/shadow9-1-1/Tarteeb/issues/40),
[persistence #46](https://github.com/shadow9-1-1/Tarteeb/issues/46), and
[feedback #47](https://github.com/shadow9-1-1/Tarteeb/issues/47).

Consumers: [Campus #25](https://github.com/shadow9-1-1/Tarteeb/issues/25) needs
[recurring meetings #55](https://github.com/shadow9-1-1/Tarteeb/issues/55),
[conflict warnings #64](https://github.com/shadow9-1-1/Tarteeb/issues/64) and
[study slots #69](https://github.com/shadow9-1-1/Tarteeb/issues/69).
[Personal #26](https://github.com/shadow9-1-1/Tarteeb/issues/26) needs
[planner #73](https://github.com/shadow9-1-1/Tarteeb/issues/73),
[time blocks #74](https://github.com/shadow9-1-1/Tarteeb/issues/74),
[conflicts #75](https://github.com/shadow9-1-1/Tarteeb/issues/75) and
[task suggestions #87](https://github.com/shadow9-1-1/Tarteeb/issues/87).
Use common domain services for these consumers; [Quality #28](https://github.com/shadow9-1-1/Tarteeb/issues/28)
coordinates release evidence.

## Milestone risks and coordination decisions

Recorded on 2026-11-30. Owners/reviewers and calendar due dates remain unassigned
in this tracker; the team must record them on the relevant issues. Week labels
alone do not establish lateness. Proposed policies below need implementation
decisions on their child issues; no milestones or provider choices change here.

| Milestone / risk | Decision or required resolution | Tracking |
| --- | --- | --- |
| M2: holiday provider and adapter are missing | Document provider terms and chosen country/year contract; verify an actual HTTPS success and test response parsing, timeout, malformed JSON and network failure. Do not call generic Firebase tests external holiday API evidence. | #92, #98 |
| M2: holiday failure could disable the planner | Keep holiday loading/retry separate from task state. Specify fallback, country/year cache keys and visible freshness. A failed holiday request must not disable task creation; full device-offline durable writes are separately limited by the server-only repository contract. Do not claim offline persistence from a demo fallback. | #17, #46, #92, #98 |
| M3: incomplete busy-event data yields false availability | Define eligible sources, owner/mode scope, archived-record treatment, recurrence expansion and read-failure behavior. Include events beginning before the search window; a start-time-only query misses spanning events. | #40, #55, #88, #89 |
| M3: timezone/recurrence policies are unfinished | Retain the schema's inclusive-start/exclusive-end convention and date-only values. Decide DST ambiguity, working-window boundaries and treatment of unscheduled/date-only tasks; do not invent occupied durations for deadlines. | #14, #88, #89, #99 |
| M3: ranking could vary across views or runs | Specify priority/deadline/duration precedence, missing values, overdue handling and stable ID tie-breaks. Exclude completed tasks and inject any reference clock; reuse the service in Personal suggestions. | #37, #87, #90 |
| M3: suggestions could overwrite changes made after preview | Revalidate current records before applying a confirmed proposal and define stale-preview behavior. Cancel/dismiss must produce zero writes; duplicate submission must not apply twice. Preserve the deliberate-overlap option separately from automatic suggestions. | #17, #88, #91 |
| M3: duplicated mode-specific algorithms | Coordinate one shared overlap/free-slot/ranking contract before Campus and Personal wire their UIs; cover both modes with the same boundary cases. | #64, #69, #75, #87–#91 |
| M3/M4: no reviewed PRs or feature test runs | Attach reviewed PRs and exact tested commits; existing schema tests and sample calendars are insufficient for planning acceptance. Rehearse API failure without making tasks unavailable. | #23, #96, #98, #102–#104 |
| Future: external permissions and data flows are unresolved | Keep #93/#94 outside semester gates. Document consent, token lifecycle and user-reviewed writes before enabling future integrations; do not put OAuth credentials into planning records. | #93, #94, #101 |

## Related tests, verification and pull requests

Links pin existing evidence to the inspected commit. Historical results are
reported by those documents; application tests and live external API calls were
not run for this coordination-only change. Foundation coverage does not establish
acceptance of any integration child. Every group still needs a reviewed PR link.

| Requirements | Existing evidence | Missing feature verification | PR |
| --- | --- | --- | --- |
| #88–#90 | [Schema codec tests](https://github.com/shadow9-1-1/Tarteeb/blob/dfe533d0cddff4925009fd07d9f188f5a0fa0012/TheCode/test/features/shared/planning/data/document_codec_test.dart); [schema/time contract](https://github.com/shadow9-1-1/Tarteeb/blob/dfe533d0cddff4925009fd07d9f188f5a0fa0012/TheCode/docs/schema/firestore-schema.md) | Validated models only. Add overlap containment/touching/edit-self tests, clipped/merged busy intervals, empty versus fully occupied days, DST/recurrence and deterministic ordering/ties/missing fields. | Pending |
| #88–#91 | [Repository tests](https://github.com/shadow9-1-1/Tarteeb/blob/dfe533d0cddff4925009fd07d9f188f5a0fa0012/TheCode/test/features/shared/planning/repository_conventions_test.dart); [Android Firestore tests](https://github.com/shadow9-1-1/Tarteeb/blob/dfe533d0cddff4925009fd07d9f188f5a0fa0012/TheCode/integration_test/firestore_schema_test.dart); [recorded repository verification](https://github.com/shadow9-1-1/Tarteeb/blob/dfe533d0cddff4925009fd07d9f188f5a0fa0012/TheCode/docs/repository-conventions.md) | Records 162 unit/widget and 8 Android integration tests passing for repository work; add feature-level mode isolation, stale proposal, acknowledged-save and read-failure scenarios. | Pending |
| #91 | [Shared widget tests](https://github.com/shadow9-1-1/Tarteeb/blob/dfe533d0cddff4925009fd07d9f188f5a0fa0012/TheCode/test/core/widgets/app_widgets_test.dart); [widget contract](https://github.com/shadow9-1-1/Tarteeb/blob/dfe533d0cddff4925009fd07d9f188f5a0fa0012/TheCode/docs/shared-widgets.md) | Generic confirmation behavior only. Prove preview/cancel/dismiss makes no event writes, confirmation applies only reviewed changes, and retries do not duplicate them. | Pending |
| #92 | No holiday adapter or feature test evidence found | Under #98, mock success, invalid schema/JSON, timeout and no network; assert country/year correctness, date-only display, fallback freshness and continued task creation. Record a separate real-provider smoke result. | Pending |
| #93–#94 | No implementation acceptance evidence linked | Future: OAuth consent/revocation and permission-before-data-transfer/review-before-task-creation tests remain pending. | Pending |

Verification coordination:
[mode/feature scenarios #96](https://github.com/shadow9-1-1/Tarteeb/issues/96),
[holiday API robustness #98](https://github.com/shadow9-1-1/Tarteeb/issues/98),
[timezone boundaries #99](https://github.com/shadow9-1-1/Tarteeb/issues/99),
[accessibility #100](https://github.com/shadow9-1-1/Tarteeb/issues/100),
[privacy/rules #101](https://github.com/shadow9-1-1/Tarteeb/issues/101), and
[traceability #103](https://github.com/shadow9-1-1/Tarteeb/issues/103).
For each accepted child, link reviewed PRs, tested commit, commands/results and
device/OS or screenshots/video where relevant. Record shipped/deferred status in
#103; distinguish a test source link from an executed test result.

## Demo readiness gate

Current disposition: foundational data contracts exist; integrated planning/API
demo readiness is **not confirmed**. This review did not run a demo.

- [ ] For M2, select country/year and display real HTTPS provider holidays; document provider and terms. Rehearse timeout, malformed response and unavailable API with a clearly labelled fallback while task creation remains usable (#92, #98).
- [ ] For M3, propose a same-mode overlap, show the conflicting event's name and deliberately keep it; verify adjacent non-overlapping events, containment and edit-self behavior (#88).
- [ ] For M3, choose working/study hours, show free intervals excluding all relevant occupied time, and demonstrate a fully occupied day separately from an unavailable-data error (#89).
- [ ] For M3, show repeatable pending-task order for the same inputs, including missing deadlines/effort and ties; demonstrate the same ranking in Personal suggestions (#87, #90).
- [ ] Preview proposed changes, cancel/dismiss without writes, confirm only reviewed changes, and handle a stale preview without silently moving committed events (#91).
- [ ] Verify owner/mode isolation, recurring events, timezone/date-only boundaries, accessible validation and failure/retry behavior across Campus and Personal (#96, #99–#101).
- [ ] Record any agreed milestone deferrals; keep Google Calendar and AI (#93–#94) outside semester acceptance.
- [ ] Link reviewed PRs, passing checks, [release smoke #102](https://github.com/shadow9-1-1/Tarteeb/issues/102), [signed APK #21](https://github.com/shadow9-1-1/Tarteeb/issues/21), [fictional-data/offline fallback #104](https://github.com/shadow9-1-1/Tarteeb/issues/104) and [presentation rehearsal #23](https://github.com/shadow9-1-1/Tarteeb/issues/23) before final demo sign-off.
