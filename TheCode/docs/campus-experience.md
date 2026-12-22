# [EPIC] Campus Experience

## Objective

Course and semester organization, assignments, exams and study sessions.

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

Tracking issue: [#25](https://github.com/shadow9-1-1/Tarteeb/issues/25).
All 18 requirement children are OPEN. The epic is assigned to M2, with 5 M2 MVP
children, 11 M3 extended children and 2 Future children. No acceptance criterion
is signed off by this inventory. No pull requests were returned by the
repository's all-state PR query; PR links remain outstanding.

Use the [area:campus filter](https://github.com/shadow9-1-1/Tarteeb/issues?q=is%3Aissue%20label%3Aarea%3Acampus).
Shared-platform and quality dependencies have separate area labels and are
linked below. Child checkboxes mean accepted delivery, not scaffolding or demo
coverage. Future requirements are outside semester acceptance unless explicitly
rescheduled; any agreed deferral of milestone scope needs a recorded rationale.

## Requirement issue links

### M2 · Week 8 · Core & Data — required MVP

- [ ] [#53 · FR-C01 — Create, edit and archive courses](https://github.com/shadow9-1-1/Tarteeb/issues/53)
- [ ] [#54 · FR-C02 — Course details with assignments and upcoming events](https://github.com/shadow9-1-1/Tarteeb/issues/54)
- [ ] [#57 · FR-C05 — Course-linked assignments with due date, status and priority](https://github.com/shadow9-1-1/Tarteeb/issues/57)
- [ ] [#58 · FR-C06 — Assignments sorted by due date and course](https://github.com/shadow9-1-1/Tarteeb/issues/58)
- [ ] [#62 · FR-C10 — Assignment, exam and class reminders](https://github.com/shadow9-1-1/Tarteeb/issues/62)

### M3 · Week 12 · Finalize & Release — extended

- [ ] [#55 · FR-C03 — Recurring lecture, lab and tutorial meetings](https://github.com/shadow9-1-1/Tarteeb/issues/55) · [Implementation and verification](course-meetings.md)
- [ ] [#56 · FR-C04 — Weekly academic timetable](https://github.com/shadow9-1-1/Tarteeb/issues/56) · [Implementation and verification](timetable.md)
- [ ] [#59 · FR-C07 — Course-linked exams with time, duration and location](https://github.com/shadow9-1-1/Tarteeb/issues/59) · [Implementation and verification](course-exams.md)
- [ ] [#60 · FR-C08 — Upcoming exams and countdowns](https://github.com/shadow9-1-1/Tarteeb/issues/60) · [Implementation and verification](upcoming-exams.md)
- [ ] [#61 · FR-C09 — Scheduled study sessions and focus timer link](https://github.com/shadow9-1-1/Tarteeb/issues/61) · [Implementation and verification](study-sessions.md)
- [ ] [#63 · FR-C11 — Course study minutes and completion metrics](https://github.com/shadow9-1-1/Tarteeb/issues/63) · [Implementation and verification](course-progress.md)
- [ ] [#64 · FR-C12 — Overlapping meetings and activities](https://github.com/shadow9-1-1/Tarteeb/issues/64) · [Implementation and verification](schedule-conflicts.md)
- [ ] [#65 · FR-C13 — Configurable GPA estimate](https://github.com/shadow9-1-1/Tarteeb/issues/65) · [Implementation and verification](gpa-estimator.md)
- [ ] [#66 · FR-C14 — Course URLs and notes](https://github.com/shadow9-1-1/Tarteeb/issues/66) · [Implementation and verification](course-resources.md)
- [ ] [#68 · FR-C16 — Assignment subtasks](https://github.com/shadow9-1-1/Tarteeb/issues/68) · [Implementation and verification](assignment-subtasks.md)
- [ ] [#69 · FR-C17 — Suggested free study slots](https://github.com/shadow9-1-1/Tarteeb/issues/69) · [Implementation and verification](study-slots.md)

### Future — outside semester acceptance

- [ ] [#67 · FR-C15 — PDF/image attachments with access and size limits](https://github.com/shadow9-1-1/Tarteeb/issues/67) · [Implementation and verification](course-files.md)
- [ ] [#70 · FR-C18 — Approved university schedule imports](https://github.com/shadow9-1-1/Tarteeb/issues/70) · [SS-to-ical implementation and verification](university-import.md)

## Integration paths and remaining work

Inspected baseline: [51de381](https://github.com/shadow9-1-1/Tarteeb/commit/51de381cd7877f77f05a02bf2edb7ca36b972d9b).
These are observed boundaries and proposed next steps, not completed integrations.

| Area / children | Existing path | Remaining work |
| --- | --- | --- |
| Courses and terms — #53–#54 | Campus screens → `campusDataProvider` → `campusSourceProvider` → fixed `sampleCampus`; separate `courses` providers expose `CourseDocument` with term, color and credits | Connect authenticated course reads/writes and validated editing. Show real related assignments/events; explain archive effects on linked records. A `term` field is not a complete semester-management UI. |
| Meetings and timetable — #55–#56 | `MeetingDocument` and `meetings` providers hold course, weekday, local start/end, IANA timezone and inclusive term dates | Implement recurrence expansion, DST policy, meeting editor and a week grouped by day/time. The current sample schedule uses display strings and cannot verify recurrence. |
| Assignments — #57–#58, #68 | `TaskDocument.courseId` supports same-owner Campus course links; `planningTasks` repositories exist. Shared task UI still uses `InMemoryTaskRepository` | Connect course-linked task creation and both task/course lists; sort timed/date-only deadlines consistently. Define separately completed subtasks and their persistence before claiming #68. |
| Exams — #59–#60 | `CalendarDocument` supports timed events linked to a course, but schema v1 has no dedicated exam type or location field | Resolve exam representation, location and validation with schema/rules owners; then implement editor, upcoming list and clock-based countdowns. Existing generic events do not establish full exam coverage. |
| Study sessions and metrics — #61, #63 | Calendar course links can provide scheduling context; `FocusDocument` stores completed active duration and either a task or course link | Define planned study versus completed focus records, connect timer navigation, save once, and aggregate persisted history per course. Define how task-linked focus contributes without double counting. |
| Reminders — #62 | Shared notification requirement #41 defines the lifecycle; no Campus scheduling adapter is connected | Schedule reminders from saved sources, replace/cancel on edit/archive, and handle OS permission denial. Resolve the M2 dependency on M3 exam and meeting creation. |
| Conflicts and study suggestions — #64, #69 | Meeting/calendar records preserve intervals; Smart Planning owns shared overlap/free-interval requirements | Reuse one interval policy and recurring-occurrence projection; include all eligible constraints and require user confirmation before saving suggested sessions. |
| GPA and resources — #65–#67, #70 | Courses have optional credits; Resources is an explicit placeholder | Add validated grades/configurable scales and a clearly labelled estimate; define course note/URL persistence. Uploads and university imports remain Future, with no working integration claimed. |

Foundation dependencies:
[Campus demo #10](https://github.com/shadow9-1-1/Tarteeb/issues/10),
[router #8](https://github.com/shadow9-1-1/Tarteeb/issues/8),
[task flows #12](https://github.com/shadow9-1-1/Tarteeb/issues/12),
[Firebase #4](https://github.com/shadow9-1-1/Tarteeb/issues/4),
[schema #14](https://github.com/shadow9-1-1/Tarteeb/issues/14),
[security rules #15](https://github.com/shadow9-1-1/Tarteeb/issues/15), and
[repository conventions #17](https://github.com/shadow9-1-1/Tarteeb/issues/17).

Coordinate with [Shared Platform #24](https://github.com/shadow9-1-1/Tarteeb/issues/24)
for [authentication #30](https://github.com/shadow9-1-1/Tarteeb/issues/30),
[task CRUD #36](https://github.com/shadow9-1-1/Tarteeb/issues/36),
[calendar #40](https://github.com/shadow9-1-1/Tarteeb/issues/40),
[notifications #41](https://github.com/shadow9-1-1/Tarteeb/issues/41),
[focus timer #42](https://github.com/shadow9-1-1/Tarteeb/issues/42),
[focus history #43](https://github.com/shadow9-1-1/Tarteeb/issues/43),
[persistence #46](https://github.com/shadow9-1-1/Tarteeb/issues/46), and
[feedback #47](https://github.com/shadow9-1-1/Tarteeb/issues/47).
Coordinate with [Smart Planning #27](https://github.com/shadow9-1-1/Tarteeb/issues/27)
on [overlap #88](https://github.com/shadow9-1-1/Tarteeb/issues/88),
[free intervals #89](https://github.com/shadow9-1-1/Tarteeb/issues/89) and
[confirmation #91](https://github.com/shadow9-1-1/Tarteeb/issues/91), and with
[Quality #28](https://github.com/shadow9-1-1/Tarteeb/issues/28) for release evidence.

## Milestone risks and coordination decisions

Recorded on 2026-11-30. Owners/reviewers and calendar due dates remain unassigned
in this tracker; the team must record them on the relevant issues. Week labels
alone do not establish a missed calendar deadline. Proposed scope resolutions
below are pending team decisions; this update changes no child milestones.

| Milestone / risk | Decision or required resolution | Tracking |
| --- | --- | --- |
| M2: demo data is separate from authenticated repositories | Connect real auth and owner-scoped course/task providers before validating persisted Campus journeys. Invalidate related lists/details only after acknowledged writes and clear old-owner state on account changes. | #30, #46, #53, #54, #57, #58 |
| M2: reminders depend on M3 producers | #62 includes exams and classes, while #59 exam creation and #55 recurring meetings are M3. Agree whether prerequisites move earlier or reminder scope is explicitly split/deferred; leave #62 unaccepted until the decision and evidence cover its criteria. | #41, #55, #59, #62 |
| M2: archiving a course leaves dependents | Existing schema preserves references and does not cascade archive. Define the confirmation message, visibility of active linked work and reminder cancellation behavior; do not assume automatic deletion. | #53, #54, #57, #62 |
| M2: schema/rules tests do not prove live UI persistence | Record rules rollout and test Android CRUD in the intended environment. Repository documentation reports live deny-all rules pending rollout. | #15, #46, #53, #57 |
| M3: recurrence and countdowns need real dates | Specify timezone/DST, term boundaries, date-only deadlines, midnight and back-to-back event behavior before timetable, conflict or countdown sign-off. | #55, #56, #60, #64, #69, #99 |
| M3: exam, course notes, grades and subtask fields are not complete schema features | Review models, strict codecs, rules and migration together before introducing new persisted fields. Do not encode unvalidated structured state into display text. | #14, #15, #59, #65, #66, #68 |
| M3: study totals could double count | Keep planned sessions distinct from completed active time; use stable focus IDs and define attribution for course-linked versus assignment-linked sessions. GPA must be labelled an estimate and handle zero credits. | #43, #61, #63, #65 |
| M3: no PR acceptance evidence | Attach reviewed PRs and requirement-specific results to the children and this tracker; foundation test coverage alone cannot close Campus requirements. | #95, #96, #103 |
| M4: fixed mock week can resemble a live schedule | Identify fictional dates during the demo and rehearse persistent journeys separately, with a safe offline fallback. Future uploads/imports remain explicitly unavailable. | #23, #67, #70, #102, #104 |

## Related tests, verification and pull requests

Links pin evidence to the inspected commit. Historical results are reported by
the linked documents; application tests were not rerun for this documentation
change. Coverage below is partial and does not imply requirement acceptance.
Every group still needs a reviewed PR link.

| Requirements | Existing evidence | Limits / missing verification | PR |
| --- | --- | --- | --- |
| #53–#54, #56, #58 | [Campus widget tests](https://github.com/shadow9-1-1/Tarteeb/blob/51de381cd7877f77f05a02bf2edb7ca36b972d9b/TheCode/test/app/campus_test.dart); [Phase 1 verification and screenshots](https://github.com/shadow9-1-1/Tarteeb/blob/51de381cd7877f77f05a02bf2edb7ca36b972d9b/TheCode/docs/phase-1-campus.md) | Covers demo navigation, filtered course details, missing IDs, guarded links, loading/empty/error/retry and responsive layout; no persisted course CRUD or real timetable sorting demonstrated. | Pending |
| #53, #55, #57, #61 | [Schema codec tests](https://github.com/shadow9-1-1/Tarteeb/blob/51de381cd7877f77f05a02bf2edb7ca36b972d9b/TheCode/test/features/shared/planning/data/document_codec_test.dart); [Android Firestore tests](https://github.com/shadow9-1-1/Tarteeb/blob/51de381cd7877f77f05a02bf2edb7ca36b972d9b/TheCode/integration_test/firestore_schema_test.dart); [rules tests](https://github.com/shadow9-1-1/Tarteeb/blob/51de381cd7877f77f05a02bf2edb7ca36b972d9b/TheCode/test/firestore_rules/security.test.mjs) | Model validation, ownership, mode isolation, linked targets and archive behavior have foundation coverage; course/assignment UI, recurrence and study-timer integration remain pending. | Pending |
| #53–#54, #57–#58 | [Repository tests](https://github.com/shadow9-1-1/Tarteeb/blob/51de381cd7877f77f05a02bf2edb7ca36b972d9b/TheCode/test/features/shared/planning/repository_conventions_test.dart); [feedback tests](https://github.com/shadow9-1-1/Tarteeb/blob/51de381cd7877f77f05a02bf2edb7ca36b972d9b/TheCode/test/app/repository_feedback_test.dart); [recorded verification](https://github.com/shadow9-1-1/Tarteeb/blob/51de381cd7877f77f05a02bf2edb7ca36b972d9b/TheCode/docs/repository-conventions.md) | Records 162 unit/widget and 8 Android integration tests passing for the repository work; this does not verify integrated Campus acceptance. | Pending |
| #57–#58, #68 | [Shared task flow tests](https://github.com/shadow9-1-1/Tarteeb/blob/51de381cd7877f77f05a02bf2edb7ca36b972d9b/TheCode/test/app/task_flow_test.dart); [mock-flow verification](https://github.com/shadow9-1-1/Tarteeb/blob/51de381cd7877f77f05a02bf2edb7ca36b972d9b/TheCode/docs/shared-task-flows.md) | In-memory create/edit/status coverage; course association, durable sorting and separately completed subtasks remain pending. | Pending |
| #59–#60, #62–#66 | No complete feature acceptance evidence linked | Add exam/countdown, device reminder, metrics, conflict, GPA and resource scenarios under the child issues and quality issues below. | Pending |
| #69 | [Study slot checks and screenshot](study-slots.md) · [Android integration test](../integration_test/study_slots_test.dart) | Covers confirmation, course identity, mode isolation and reload. Concurrent saves on separate devices can still overlap. | Pending |
| #67, #70 | No implementation acceptance evidence linked | Future uploads/imports; the Resources placeholder is not upload verification. | Pending |

Verification coordination:
[auth/task/mode E2E #95](https://github.com/shadow9-1-1/Tarteeb/issues/95),
[Campus scenarios #96](https://github.com/shadow9-1-1/Tarteeb/issues/96),
[notifications #97](https://github.com/shadow9-1-1/Tarteeb/issues/97),
[timezone/timer #99](https://github.com/shadow9-1-1/Tarteeb/issues/99),
[accessibility #100](https://github.com/shadow9-1-1/Tarteeb/issues/100),
[privacy/rules #101](https://github.com/shadow9-1-1/Tarteeb/issues/101), and
[traceability #103](https://github.com/shadow9-1-1/Tarteeb/issues/103).
For each accepted child, link the reviewed PR, tested commit, command/results and
device/OS or screenshots/video where relevant. Record shipped/deferred status in
#103 and distinguish a test source link from an actual test-run result.

## Demo readiness gate

Current disposition: offline Campus previews are documented; integrated demo
readiness is **not confirmed**. This review did not run a demo.

- [ ] Sign in, open Campus, create/edit courses for distinguishable terms, and demonstrate stable IDs, validation and archive confirmation for linked records (#53).
- [ ] Create an owned course assignment, confirm it appears in course detail and task lists, sort deadlines, update status, and verify persistence after relaunch/logout/login (#54, #57, #58, #46).
- [ ] Reject another user's course link and prevent Campus data appearing in Personal views; exercise loading, empty, failure and explicit retry (#57, #95, #101).
- [ ] Demonstrate the agreed M2 reminder scope on Android, including denied permission and source edit/archive rescheduling or cancellation; resolve the M2/M3 dependency before sign-off (#41, #55, #59, #62, #97).
- [ ] For M3, show term-bounded recurring meetings, the weekly timetable, valid exams/countdowns and timezone/conflict boundaries (#55, #56, #59, #60, #64, #99).
- [ ] For M3, schedule study, run/resume focus, record one completed session and derive course metrics; verify GPA edge cases, course URLs/notes, subtasks and confirmed study suggestions (#61, #63, #65, #66, #68, #69).
- [ ] Record any agreed milestone deferrals; keep Future #67 and #70 outside semester acceptance.
- [ ] Link reviewed PRs, passing checks, [release smoke #102](https://github.com/shadow9-1-1/Tarteeb/issues/102), [signed APK #21](https://github.com/shadow9-1-1/Tarteeb/issues/21), [fictional-data/offline fallback #104](https://github.com/shadow9-1-1/Tarteeb/issues/104) and [presentation rehearsal #23](https://github.com/shadow9-1-1/Tarteeb/issues/23) before final demo sign-off.
