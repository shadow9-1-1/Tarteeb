# [EPIC] Personal Experience

## Objective

Daily plans, habits, goals, routines and personal productivity.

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

Tracking issue: [#26](https://github.com/shadow9-1-1/Tarteeb/issues/26).
All 17 requirement children are OPEN. The epic is assigned to M2, with 6 M2 MVP
children, 10 M3 extended children and 1 Future child. No acceptance criterion is
signed off by this inventory. No pull requests were returned by the repository's
all-state PR query; reviewed PR evidence remains outstanding.

Use the [area:personal filter](https://github.com/shadow9-1-1/Tarteeb/issues?q=is%3Aissue%20label%3Aarea%3Apersonal).
Dependencies with other area labels are linked below. Child checkboxes represent
accepted delivery, not scaffolding or sample UI coverage. Record any agreed
milestone deferral with a rationale; Future scope is outside semester acceptance
unless explicitly rescheduled.

## Requirement issue links

### M2 · Week 8 · Core & Data — required MVP

- [ ] [#71 · FR-P01 — Daily dashboard with tasks, events and routine/habit actions](https://github.com/shadow9-1-1/Tarteeb/issues/71)
- [ ] [#72 · FR-P02 — Dated personal tasks and checklists](https://github.com/shadow9-1-1/Tarteeb/issues/72)
- [ ] [#73 · FR-P03 — Daily and weekly task planner](https://github.com/shadow9-1-1/Tarteeb/issues/73)
- [ ] [#76 · FR-P06 — Habits with weekdays/frequency and reminders](https://github.com/shadow9-1-1/Tarteeb/issues/76)
- [ ] [#77 · FR-P07 — Habit completion by date and current streak](https://github.com/shadow9-1-1/Tarteeb/issues/77)
- [ ] [#83 · FR-P13 — User-initiated focus linked to personal tasks](https://github.com/shadow9-1-1/Tarteeb/issues/83)

### M3 · Week 12 · Finalize & Release — extended

- [ ] [#74 · FR-P04 — Calendar time blocks](https://github.com/shadow9-1-1/Tarteeb/issues/74)
- [ ] [#75 · FR-P05 — Conflicting time blocks and events](https://github.com/shadow9-1-1/Tarteeb/issues/75)
- [ ] [#78 · FR-P08 — Goals with target dates and milestones](https://github.com/shadow9-1-1/Tarteeb/issues/78)
- [ ] [#79 · FR-P09 — Milestone-derived goal progress](https://github.com/shadow9-1-1/Tarteeb/issues/79)
- [ ] [#80 · FR-P10 — Personal projects grouping tasks](https://github.com/shadow9-1-1/Tarteeb/issues/80)
- [ ] [#81 · FR-P11 — Reusable morning/evening/custom routines](https://github.com/shadow9-1-1/Tarteeb/issues/81)
- [ ] [#82 · FR-P12 — Daily/weekly task and habit repeats](https://github.com/shadow9-1-1/Tarteeb/issues/82)
- [ ] [#84 · FR-P14 — Task, focus and habit summaries](https://github.com/shadow9-1-1/Tarteeb/issues/84)
- [ ] [#85 · FR-P15 — Task-linked and independent quick notes](https://github.com/shadow9-1-1/Tarteeb/issues/85)
- [ ] [#87 · FR-P17 — Task-order suggestions from priority, deadline and effort](https://github.com/shadow9-1-1/Tarteeb/issues/87)

### Future — outside semester acceptance

- [ ] [#86 · FR-P16 — Eisenhower urgent/important view](https://github.com/shadow9-1-1/Tarteeb/issues/86)

## Integration paths and remaining work

Inspected baseline: [52287c1](https://github.com/shadow9-1-1/Tarteeb/commit/52287c1aa997d40ad3bf69ad2b9d26a400873092).
These are observed boundaries and proposed next steps, not completed integrations.

| Area / children | Existing path | Remaining integration / acceptance evidence |
| --- | --- | --- |
| Dashboard and tasks — #71–#72 | Dashboard/list share `tasksProvider(TaskMode.personal)` and derived `personalTaskProgressProvider`; `TaskActions` writes to `InMemoryTaskRepository`. Separate `planningTasks` providers expose owner-bound Firestore tasks | Connect authenticated task persistence, dated controls and checklists. Define today's eligible records and refresh dashboard counts after acknowledged changes; prove relaunch/logout-login and mode isolation. |
| Planner, time blocks and conflicts — #73–#75 | `personalDataProvider` supplies fixed display-string planner blocks; `CalendarDocument` and `calendarEvents` providers support real timed records | Build dated daily/weekly planning, validated time-block editing and shared overlap detection. Derive task deadlines from source records rather than duplicating them as independent events. |
| Habits and streaks — #76–#77, #82 | `HabitDocument` and `habits` providers store selected weekdays, local reminder minute, timezone and start date. Dashboard habits/streaks are read-only fixtures | Connect habit editing/reminders; add an owner-scoped, date-keyed completion model, rules and repository. Enforce one log per habit/local date and compute streaks over scheduled days. Implement repeat generation without duplicate occurrences. |
| Goals, projects and routines — #78–#81 | Current `PlanningRepositories` has no goal, milestone, project or routine repository | Define validated persistence and relationships, goal/milestone completion, project membership and reusable routine behavior; add UI and empty/error states. Task category/tags alone do not implement these requirements. |
| Focus and summaries — #83–#84 | Local focus preferences and completed `FocusDocument` records with same-owner/same-mode task links exist; dashboard focus minutes are fixed sample values | Connect user-started task focus to the timer, suspend/resume and idempotent completion storage. Derive summaries from durable task, focus and habit histories with explicit date windows. |
| Notes and suggested order — #85, #87 | Task models contain notes, priority, due-date and effort fields; the task UI exposes only a subset. No independent-note repository exists | Implement independent/task-linked quick notes and stable deterministic ordering using validated inputs. Reuse shared ranking/confirmation behavior; suggested order must not silently reschedule tasks. |
| Eisenhower view — #86 | No acceptance evidence linked | Keep Future scope separate; define urgency/importance inputs before implementation. |

Foundation dependencies:
[Personal demo #11](https://github.com/shadow9-1-1/Tarteeb/issues/11),
[router #8](https://github.com/shadow9-1-1/Tarteeb/issues/8),
[task flows #12](https://github.com/shadow9-1-1/Tarteeb/issues/12),
[Firebase #4](https://github.com/shadow9-1-1/Tarteeb/issues/4),
[schema #14](https://github.com/shadow9-1-1/Tarteeb/issues/14),
[security #15](https://github.com/shadow9-1-1/Tarteeb/issues/15),
[settings #16](https://github.com/shadow9-1-1/Tarteeb/issues/16), and
[repository conventions #17](https://github.com/shadow9-1-1/Tarteeb/issues/17).

Coordinate with [Shared Platform #24](https://github.com/shadow9-1-1/Tarteeb/issues/24)
for [authentication #30](https://github.com/shadow9-1-1/Tarteeb/issues/30),
[task CRUD #36](https://github.com/shadow9-1-1/Tarteeb/issues/36),
[extended task fields #37](https://github.com/shadow9-1-1/Tarteeb/issues/37),
[calendar #40](https://github.com/shadow9-1-1/Tarteeb/issues/40),
[notifications #41](https://github.com/shadow9-1-1/Tarteeb/issues/41),
[focus timer #42](https://github.com/shadow9-1-1/Tarteeb/issues/42),
[focus history #43](https://github.com/shadow9-1-1/Tarteeb/issues/43),
[persistence #46](https://github.com/shadow9-1-1/Tarteeb/issues/46),
[feedback #47](https://github.com/shadow9-1-1/Tarteeb/issues/47), and
[summaries #48](https://github.com/shadow9-1-1/Tarteeb/issues/48).
Coordinate with [Smart Planning #27](https://github.com/shadow9-1-1/Tarteeb/issues/27)
on [overlap #88](https://github.com/shadow9-1-1/Tarteeb/issues/88),
[ranking #90](https://github.com/shadow9-1-1/Tarteeb/issues/90) and
[confirmation #91](https://github.com/shadow9-1-1/Tarteeb/issues/91), and with
[Quality #28](https://github.com/shadow9-1-1/Tarteeb/issues/28) for release evidence.

## Milestone risks and coordination decisions

Recorded on 2026-11-30. Owners/reviewers and calendar due dates remain unassigned
in this tracker; the team must record them on the relevant issues. Week labels
alone do not establish calendar lateness. Scope resolutions below are proposed,
not approved changes to child milestones.

| Milestone / risk | Decision or required resolution | Tracking |
| --- | --- | --- |
| M2: sample dashboard and session-only tasks can look persistent | Wire authenticated repositories before accepting real daily planning; use acknowledged writes, clear old-owner state, and test relaunch and logout/login. | #30, #46, #71–#73 |
| M2: habit logs are explicitly absent from schema v1 | Add validated date-keyed completion storage and owner rules before streak UI sign-off. Test duplicate submissions, local-date boundaries, schedule changes and skipped unscheduled days. Existing habit documents cover schedules only. | #14, #15, #76, #77 |
| M2: dated tasks/checklists are incomplete | Add dated UI and define checklist item identities/completion persistence; notes and task-level completion cannot substitute for checklists. Review strict codecs/rules for new fields. | #36, #72 |
| M2/M3: dashboard names routine actions before routine creation | #71 is M2 while #81 is M3. Agree whether routine functionality moves earlier or dashboard scope is explicitly split/deferred; do not accept the whole dashboard from sample habit cards. | #71, #81 |
| M2/M3: habit schedule and generic repeats overlap | Deliver selected-weekday schedule and streak semantics for #76–#77 in M2; coordinate reusable task/habit occurrence generation under M3 #82 without deferring the M2 habit behavior. | #76, #77, #82 |
| M2/M3: task focus depends on timer and history contracts | #83 and timer #42 are M2; completed history #43 is M3. Define which restoration/persistence #83 requires and move prerequisites or record an explicit scope decision before acceptance. | #42, #43, #83 |
| M2: emulator results do not verify deployed persistence | Record rules rollout and intended-environment Android journeys. Existing repository docs report live deny-all rules pending rollout. | #15, #46, #76, #77 |
| M3: goals/projects/routines/standalone notes need schema work | Review new models, relationships, strict converters, security rules and migration together. Derive goal progress from milestones and give zero milestones an explicit empty state. | #14, #15, #78–#81, #85 |
| M3: repeats, focus and summaries can duplicate history | Use stable occurrence/session identities, local dates for habit logs and actual active focus duration. Summaries must derive from durable history, not sample counters or planned duration. | #43, #77, #82–#84 |
| M3: conflict and ordering rules could diverge across modes | Reuse shared interval/ranking logic, define tie-breaking and date-only handling, and keep suggestions subject to confirmation. | #75, #87–#91 |
| M3/M4: no reviewed PR evidence or integrated rehearsal | Link requirement-level test results and reviewed PRs; distinguish the fixed sample day from a current daily plan and rehearse a fictional-data offline fallback. | #23, #95, #96, #102–#104 |

## Related tests, verification and pull requests

Links pin evidence to the inspected commit. Historical results are reported by
the linked documents; application tests were not rerun for this documentation
change. Test sources describe partial coverage, not acceptance of whole features.
Every group still needs a reviewed PR link.

| Requirements | Existing evidence | Limits / missing verification | PR |
| --- | --- | --- | --- |
| #71–#73, #76–#77, #83–#84 | [Personal tests](https://github.com/shadow9-1-1/Tarteeb/blob/52287c1aa997d40ad3bf69ad2b9d26a400873092/TheCode/test/app/personal_test.dart); [Phase 1 verification and screenshots](https://github.com/shadow9-1-1/Tarteeb/blob/52287c1aa997d40ad3bf69ad2b9d26a400873092/TheCode/docs/phase-1-personal.md) | Demo navigation, shared task progress, guarded links, independent retry/empty states and responsive layout. Habit streaks, planner blocks and focus totals are fixtures; no real timer or completion history verified. | Pending |
| #72–#73, #85 | [Task flow tests](https://github.com/shadow9-1-1/Tarteeb/blob/52287c1aa997d40ad3bf69ad2b9d26a400873092/TheCode/test/app/task_flow_test.dart); [mock-flow verification](https://github.com/shadow9-1-1/Tarteeb/blob/52287c1aa997d40ad3bf69ad2b9d26a400873092/TheCode/docs/shared-task-flows.md) | In-memory create/edit/status/notes only; dated planner, checklist and standalone notes acceptance remains pending. | Pending |
| #72, #74, #76, #83 | [Schema codec tests](https://github.com/shadow9-1-1/Tarteeb/blob/52287c1aa997d40ad3bf69ad2b9d26a400873092/TheCode/test/features/shared/planning/data/document_codec_test.dart); [Android Firestore tests](https://github.com/shadow9-1-1/Tarteeb/blob/52287c1aa997d40ad3bf69ad2b9d26a400873092/TheCode/integration_test/firestore_schema_test.dart); [rules tests](https://github.com/shadow9-1-1/Tarteeb/blob/52287c1aa997d40ad3bf69ad2b9d26a400873092/TheCode/test/firestore_rules/security.test.mjs) | Model validation, owner/mode isolation and valid linked records have foundation coverage; no complete personal scheduling/habit/timer flow established. | Pending |
| #71–#74, #76, #83 | [Repository tests](https://github.com/shadow9-1-1/Tarteeb/blob/52287c1aa997d40ad3bf69ad2b9d26a400873092/TheCode/test/features/shared/planning/repository_conventions_test.dart); [feedback tests](https://github.com/shadow9-1-1/Tarteeb/blob/52287c1aa997d40ad3bf69ad2b9d26a400873092/TheCode/test/app/repository_feedback_test.dart); [recorded verification](https://github.com/shadow9-1-1/Tarteeb/blob/52287c1aa997d40ad3bf69ad2b9d26a400873092/TheCode/docs/repository-conventions.md) | Records 162 unit/widget and 8 Android integration tests passing for repository work; UI/backend integration is still pending. | Pending |
| #75, #77–#82, #84–#85, #87 | No complete feature acceptance evidence linked | Add conflict, streak, goals/milestones, projects, routines, repeat deduplication, summaries, quick-note and ranking scenarios under children and quality issues. | Pending |
| #86 | No implementation acceptance evidence linked | Future scope; not a semester gate. | Pending |

Verification coordination:
[auth/task/mode E2E #95](https://github.com/shadow9-1-1/Tarteeb/issues/95),
[Personal scenarios #96](https://github.com/shadow9-1-1/Tarteeb/issues/96),
[notifications #97](https://github.com/shadow9-1-1/Tarteeb/issues/97),
[timezone/timer #99](https://github.com/shadow9-1-1/Tarteeb/issues/99),
[accessibility #100](https://github.com/shadow9-1-1/Tarteeb/issues/100),
[privacy/rules #101](https://github.com/shadow9-1-1/Tarteeb/issues/101), and
[traceability #103](https://github.com/shadow9-1-1/Tarteeb/issues/103).
For each accepted child, link the reviewed PR, tested commit, command/results and
device/OS or screenshot/video evidence where relevant. Record shipped/deferred
status in #103; a source link is not a test-run result.

## Demo readiness gate

Current disposition: offline Personal previews are documented; integrated demo
readiness is **not confirmed**. This review did not run a demo.

- [ ] Sign in, select Personal and show actual daily records; create/edit a dated task and checklist, update completion, arrange daily/weekly plans and verify dashboard refresh and persistence after relaunch/logout-login (#71–#73, #46).
- [ ] Create a selected-weekday habit, verify reminder settings and scheduled days, record completion once per local date, and show a streak following scheduled days across date/timezone boundaries (#76, #77, #97, #99).
- [ ] Start focus explicitly from a Personal task; pause/resume across suspend and verify the agreed restoration/completion behavior with no duplicate saved session (#42, #43, #83, #99).
- [ ] Reject foreign-owner/mismatched-mode links, clear old-owner UI after account replacement, and exercise loading, empty, validation, denied-notification and retry states (#95, #97, #101).
- [ ] For M3, create valid time blocks, show conflicts, edit goals/milestones and zero-milestone progress, group tasks into projects and reuse routines (#74, #75, #78–#81).
- [ ] For M3, repeat tasks/habits without duplicate occurrences, derive summaries from recorded history, create linked/independent notes and confirm stable task-order suggestions (#82, #84, #85, #87).
- [ ] Resolve M2/M3 dependencies and record any agreed deferrals; keep Future #86 outside semester acceptance.
- [ ] Link reviewed PRs, passing checks, [release smoke #102](https://github.com/shadow9-1-1/Tarteeb/issues/102), [signed APK #21](https://github.com/shadow9-1-1/Tarteeb/issues/21), [fictional-data/offline fallback #104](https://github.com/shadow9-1-1/Tarteeb/issues/104) and [presentation rehearsal #23](https://github.com/shadow9-1-1/Tarteeb/issues/23) before final demo sign-off.
