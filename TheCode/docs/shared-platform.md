# [EPIC] Shared Platform

## Objective
Identity, mode state, tasks, calendar, focus, preferences, analytics.

Use this issue to coordinate related requirement issues; use the area label to filter and an issue link list to track work.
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
Reviewed PR merged into the integration branch; acceptance criteria checked; relevant documentation updated.

## Coordination snapshot — 2026-11-30 (Africa/Cairo)

Tracking issue: [#24](https://github.com/shadow9-1-1/Tarteeb/issues/24).
All 24 requirement children below exist and are OPEN. Checkboxes represent accepted
delivery, not the presence of scaffolding or a passing foundation test. No child
is signed off by this review. No pull requests were returned by the repository's
all-state PR query; PR evidence remains outstanding.

Use the [area:shared filter](https://github.com/shadow9-1-1/Tarteeb/issues?q=is%3Aissue%20label%3Aarea%3Ashared)
for the shared backlog. Foundation, authentication, integration and quality
dependencies use other area labels and are linked separately below.

The epic currently has the M1 tracking milestone; its requirement children span
M2, M3 and Future. M1 demo evidence does not complete the epic. M2 has 15 required
MVP children, M3 has 7 extended children, and 2 children remain Future. Evaluate
each milestone against its own child acceptance criteria; record any agreed
deferral explicitly without silently changing labels or milestones.

## Requirement issue links

### M2 · Week 8 · Core & Data — required MVP

- [ ] [#29 · FR-S01 — Registration and private profile](https://github.com/shadow9-1-1/Tarteeb/issues/29)
- [ ] [#30 · FR-S02 — Sign-in and secure logout](https://github.com/shadow9-1-1/Tarteeb/issues/30)
- [ ] [#31 · FR-S03 — Password reset](https://github.com/shadow9-1-1/Tarteeb/issues/31)
- [ ] [#32 · FR-S04 — Default mode at onboarding](https://github.com/shadow9-1-1/Tarteeb/issues/32)
- [ ] [#33 · FR-S05 — Restore mode and preferences](https://github.com/shadow9-1-1/Tarteeb/issues/33)
- [ ] [#35 · FR-S07 — Mode dashboard and counts](https://github.com/shadow9-1-1/Tarteeb/issues/35)
- [ ] [#36 · FR-S08 — Owner-scoped task CRUD](https://github.com/shadow9-1-1/Tarteeb/issues/36)
- [ ] [#38 · FR-S10 — Required fields and date/time validation](https://github.com/shadow9-1-1/Tarteeb/issues/38)
- [ ] [#39 · FR-S11 — Complete/reopen tasks and refresh counts](https://github.com/shadow9-1-1/Tarteeb/issues/39)
- [ ] [#40 · FR-S12 — Day/week/month calendar](https://github.com/shadow9-1-1/Tarteeb/issues/40)
- [ ] [#41 · FR-S13 — Local notification lifecycle](https://github.com/shadow9-1-1/Tarteeb/issues/41)
- [ ] [#42 · FR-S14 — Configurable focus timer](https://github.com/shadow9-1-1/Tarteeb/issues/42)
- [ ] [#45 · FR-S17 — Profile, theme and notification preferences](https://github.com/shadow9-1-1/Tarteeb/issues/45)
- [ ] [#46 · FR-S18 — Firestore persistence across logout/login](https://github.com/shadow9-1-1/Tarteeb/issues/46)
- [ ] [#47 · FR-S19 — Loading, empty, success and error feedback](https://github.com/shadow9-1-1/Tarteeb/issues/47)

### M3 · Week 12 · Finalize & Release — extended

- [ ] [#34 · FR-S06 — Switch modes with the same account](https://github.com/shadow9-1-1/Tarteeb/issues/34)
- [ ] [#37 · FR-S09 — Extended task fields](https://github.com/shadow9-1-1/Tarteeb/issues/37)
- [ ] [#43 · FR-S15 — Persist completed focus sessions](https://github.com/shadow9-1-1/Tarteeb/issues/43)
- [ ] [#44 · FR-S16 — Search and filtering](https://github.com/shadow9-1-1/Tarteeb/issues/44)
- [ ] [#48 · FR-S20 — Task and focus summaries by date range](https://github.com/shadow9-1-1/Tarteeb/issues/48)
- [ ] [#49 · FR-S21 — Local settings persistence](https://github.com/shadow9-1-1/Tarteeb/issues/49)
- [ ] [#50 · FR-S22 — Account deletion](https://github.com/shadow9-1-1/Tarteeb/issues/50)

### Future — outside semester acceptance

- [ ] [#51 · FR-S23 — Portable data export](https://github.com/shadow9-1-1/Tarteeb/issues/51)
- [ ] [#52 · FR-S24 — English/Arabic and RTL](https://github.com/shadow9-1-1/Tarteeb/issues/52)

## Integration paths and remaining work

Source inspection baseline: [ff78b44](https://github.com/shadow9-1-1/Tarteeb/commit/ff78b44169402aec9a0286c5974c7842eea67553).
These are confirmed code boundaries and proposed next integration steps, not
claims that the complete user journeys work.

| Area / children | Existing path | Remaining integration / acceptance evidence |
| --- | --- | --- |
| Identity — #29–#31, #50 | Firebase initializes at bootstrap; route guards consume `AuthSession`; planning repositories follow Firebase `authStateChanges()` | Connect a real authentication adapter to route access and account forms. Prove registration/profile creation, reset, logout and account replacement; add confirmed deletion/reauthentication flow for M3. |
| Mode — #32–#35 | `NavigationController` owns active mode; `PreferencesNavigationStore` shares typed settings with bootstrap; Campus and Personal routes are separate | Persist default mode on the authenticated profile (#32), define profile/local precedence, and verify the same UID across mode changes with live owner-scoped data. |
| Tasks — #36–#39, #44, #46 | Task screens → `TaskActions` → `TaskRepository` → `InMemoryTaskRepository`; separately, `planningTasks` → `PlanningRepositories` → `OwnerDocumentStore` → Firestore | Bridge screens to the authenticated planning path, add due-date/extended-field controls and deletion behavior, and prove durable writes and refreshed counts. Search/filter UI remains pending. |
| Calendar / reminders — #40–#41 | Typed calendar documents, repositories and `calendarEvents` providers exist; Personal planner uses demo content | Build all three calendar views from eligible owner/mode records; integrate notification permission, schedule/edit/cancel and date/time handling. |
| Focus / analytics — #42–#43, #48 | Typed local focus preferences, focus-session documents and `focusSessions` providers exist | Implement timer lifecycle and suspend/resume, save finished sessions once, then derive date-range summaries from durable task/session records. Sample dashboard totals are not analytics acceptance. |
| Preferences / feedback — #45, #47, #49 | Typed local settings restore theme/mode/focus; shared repository error handling and acknowledged writes exist | Add profile/notification settings UI, review #49 against existing evidence, and cover feedback on every newly connected flow. Device preferences are not account data. |

Foundation dependencies:
[Firebase #4](https://github.com/shadow9-1-1/Tarteeb/issues/4),
[quality CI #5](https://github.com/shadow9-1-1/Tarteeb/issues/5),
[shared widgets #7](https://github.com/shadow9-1-1/Tarteeb/issues/7),
[router #8](https://github.com/shadow9-1-1/Tarteeb/issues/8),
[onboarding #9](https://github.com/shadow9-1-1/Tarteeb/issues/9),
[Campus demo #10](https://github.com/shadow9-1-1/Tarteeb/issues/10),
[Personal demo #11](https://github.com/shadow9-1-1/Tarteeb/issues/11),
[task flows #12](https://github.com/shadow9-1-1/Tarteeb/issues/12),
[schema #14](https://github.com/shadow9-1-1/Tarteeb/issues/14),
[security rules #15](https://github.com/shadow9-1-1/Tarteeb/issues/15),
[settings #16](https://github.com/shadow9-1-1/Tarteeb/issues/16), and
[repository conventions #17](https://github.com/shadow9-1-1/Tarteeb/issues/17).
Coordinate consumers with [Campus #25](https://github.com/shadow9-1-1/Tarteeb/issues/25),
[Personal #26](https://github.com/shadow9-1-1/Tarteeb/issues/26),
[Smart Planning #27](https://github.com/shadow9-1-1/Tarteeb/issues/27), and
[Quality #28](https://github.com/shadow9-1-1/Tarteeb/issues/28).

## Milestone risks and coordination decisions

All entries were recorded on 2026-11-30. Owners remain unassigned; the team must
name an implementer/reviewer on the linked issue before committing delivery dates.
Week labels have no calendar due dates, so lateness cannot be inferred.

| Milestone / risk | Coordination decision or required resolution | Tracking |
| --- | --- | --- |
| M2: route auth and Firebase ownership are separate | Integrate authentication before signing off persisted task journeys; verify logout/replacement clears protected UI and old-owner results. | #29, #30, #46, [E2E #95](https://github.com/shadow9-1-1/Tarteeb/issues/95) |
| M2: task UI accepts session-only writes | Use existing owner-bound repositories and server acknowledgements; test relaunch and logout/login before claiming persistence. | #36, #39, #46 |
| M2: CRUD requires deletion; current planning contract supports archive only | Resolve user-visible delete/archive semantics against #36 acceptance; do not mark CRUD complete from create/update tests. | #36, #14, #15 |
| M2: local mode exists but profile default is not wired | Decide authenticated profile versus device-local precedence and test missing profile values. Keep navigation as active-mode authority. | #32, #33, #45 |
| M2: rules tests do not prove deployed access works | Record the rules rollout and verify authenticated Android CRUD in the intended environment. Existing docs report live deny-all rules. | #15, #46, [privacy audit #101](https://github.com/shadow9-1-1/Tarteeb/issues/101) |
| M2: calendar, reminders and timer lack complete UI/device paths | Complete calendar/date-only behavior, permission denial, reminder replacement/cancellation and timer suspend/resume tests. | #40–#42, [notification tests #97](https://github.com/shadow9-1-1/Tarteeb/issues/97), [time tests #99](https://github.com/shadow9-1-1/Tarteeb/issues/99) |
| M3: summaries depend on durable history | Deliver idempotent completed-session storage before date-range analytics. [Diagnostics #18](https://github.com/shadow9-1-1/Tarteeb/issues/18) is a separate concern and does not satisfy #48. | #39, #43, #48 |
| M3: no PR evidence linked and all children still open | Attach reviewed PRs, exact tested commits and requirement-level evidence; existing commits/test suites alone do not satisfy Definition of Done. | #5, [traceability #103](https://github.com/shadow9-1-1/Tarteeb/issues/103) |
| M4: offline mock demo could be mistaken for integrated readiness | Rehearse both modes with fictional data and an explicit offline fallback; gate integrated demo on release smoke evidence. | [smoke #102](https://github.com/shadow9-1-1/Tarteeb/issues/102), [demo #104](https://github.com/shadow9-1-1/Tarteeb/issues/104), [presentation #23](https://github.com/shadow9-1-1/Tarteeb/issues/23) |

## Related tests, verification and pull requests

The links below pin existing evidence to the inspected commit. Historical test
results are reported by those documents; application tests were not rerun for
this coordination-only change. Test-source links identify coverage, not proof
that every child criterion passes. Every group still needs a reviewed PR link.

| Requirements | Existing test source | Recorded verification / limitation | PR |
| --- | --- | --- | --- |
| #29–#35 | [router tests](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/test/app/router_test.dart), [onboarding tests](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/test/app/onboarding_test.dart) | [Navigation contract](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/docs/navigation.md); demo guards do not verify real authentication. | Pending |
| #35–#39, #44 | [task flows](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/test/app/task_flow_test.dart), [mutation tests](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/test/features/shared/tasks/data/task_mutations_test.dart) | [Mock-flow verification and screenshots](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/docs/shared-task-flows.md); durable CRUD, extended fields and search remain unverified. | Pending |
| #33, #45, #49 | [settings tests](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/test/app/settings_persistence_test.dart), [Android restart test](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/integration_test/settings_persistence_test.dart) | [Settings verification](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/docs/settings.md); local theme/mode/focus only. | Pending |
| #38, #46, #47 | [repository tests](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/test/features/shared/planning/repository_conventions_test.dart), [feedback tests](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/test/app/repository_feedback_test.dart), [Android Firestore tests](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/integration_test/firestore_schema_test.dart), [rules tests](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/test/firestore_rules/security.test.mjs) | [Repository verification](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/docs/repository-conventions.md) records 162 unit/widget and 8 Android integration tests passing; UI/backend integration remains pending. | Pending |
| #40–#43, #48, #50 | [Schema codec tests](https://github.com/shadow9-1-1/Tarteeb/blob/ff78b44169402aec9a0286c5974c7842eea67553/TheCode/test/features/shared/planning/data/document_codec_test.dart) cover models only | Feature-level calendar, reminder, timer, analytics and deletion acceptance evidence remains pending under the child issues and #95, #97, #99, #101. | Pending |
| #51–#52 | No feature acceptance evidence linked | Future scope; not a semester gate. | Pending |

For each completed child, add its PR URL, tested commit, commands/results and
device/OS or screenshot/video evidence where relevant. Keep source links and
test-run results distinct. Update [#103](https://github.com/shadow9-1-1/Tarteeb/issues/103)
with the same requirement disposition; do not close a child from this inventory alone.

## Demo readiness gate

Current disposition: existing offline UI previews are documented; integrated
milestone/demo readiness is **not confirmed**. This review did not run a demo.

- [ ] Rehearse onboarding → registration → profile default mode → correct dashboard; verify reset, logout and protected-route rejection (#29–#33, #35, #95).
- [ ] Create/edit/complete/reopen/delete an owned task, verify counts and mode isolation, then relaunch and sign out/in to prove persistence (#36, #38, #39, #46).
- [ ] Show consistent day/week/month events and date-only deadlines; test notification denial, rescheduling and cancellation on Android (#40, #41, #97, #99).
- [ ] Start/pause/resume/finish focus across suspend; for M3, show one saved session and correct date-range totals (#42, #43, #48, #99).
- [ ] Show settings restoration and safe loading/empty/error/retry states; verify another account cannot read the first account's records (#33, #45, #47, #49, #101).
- [ ] Complete agreed M3 scope or record explicit deferrals with rationale; keep Future #51–#52 outside semester acceptance.
- [ ] Link reviewed PRs, passing analysis/tests, release smoke results, signed APK and a rehearsed fictional-data/offline fallback before final demo sign-off (#21, #23, #102–#104).
