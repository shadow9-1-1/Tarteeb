# [EPIC] Quality, Security and Release

## Objective

Tests, reliability, privacy, accessibility, CI and deployment.

Use this issue to coordinate related requirement issues; use the area label to
filter and the issue link lists below to track work.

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

Tracking issue: [#28](https://github.com/shadow9-1-1/Tarteeb/issues/28).
The 10 verification children (#95–#104) are OPEN: 3 in M2, 6 in M3 and 1 in M4.
Eight related CI/security/delivery issues are linked separately below and are
also OPEN. This epic has no separate FR requirement series; #103 owns the full
66-functional/16-non-functional requirement-to-test matrix. These links do not
replace that matrix or certify any child as accepted.

Use the [area:quality filter](https://github.com/shadow9-1-1/Tarteeb/issues?q=is%3Aissue%20label%3Aarea%3Aquality),
[area:security filter](https://github.com/shadow9-1-1/Tarteeb/issues?q=is%3Aissue%20label%3Aarea%3Asecurity)
and [area:release filter](https://github.com/shadow9-1-1/Tarteeb/issues?q=is%3Aissue%20label%3Aarea%3Arelease).
A quality-only filter omits security issue #101 and release deliverables.
Child checkboxes mean accepted delivery, not a test source or workflow existing.

Observed GitHub state: the Firestore security workflow has a successful hosted
run, the all-state PR query returned none, the Releases API returned no releases,
`main` reported `protected: false`, and the repository rulesets API returned none.
These are a dated snapshot, not permanent guarantees. No repository settings,
deployments or signing configuration were changed by this review.

## Verification child issue links

### M2 · Week 8 · Core & Data

- [ ] [#95 — Authentication, task and mode end-to-end integration tests](https://github.com/shadow9-1-1/Tarteeb/issues/95)
- [ ] [#97 — Notification permissions and schedule lifecycle](https://github.com/shadow9-1-1/Tarteeb/issues/97)
- [ ] [#98 — Holiday REST API robustness](https://github.com/shadow9-1-1/Tarteeb/issues/98)

### M3 · Week 12 · Finalize & Release

- [ ] [#96 — Campus and Personal feature scenarios](https://github.com/shadow9-1-1/Tarteeb/issues/96) · [UC-03 to UC-05 test map](feature-scenarios.md)
- [ ] [#99 — Timezones, daylight savings and timer resume](https://github.com/shadow9-1-1/Tarteeb/issues/99) · [Boundary and Android resume checks](focus-timer.md#automated-verification)
- [ ] [#100 — Accessibility, responsive layouts and localization readiness](https://github.com/shadow9-1-1/Tarteeb/issues/100) · [Device and widget checks](accessibility.md)
- [ ] [#101 — Privacy and rules audit for all Firestore collections](https://github.com/shadow9-1-1/Tarteeb/issues/101) · [Owner isolation and privacy checks](firestore-security.md#privacy-audit)
- [ ] [#102 — Release smoke testing and defect triage](https://github.com/shadow9-1-1/Tarteeb/issues/102)
- [ ] [#103 — Requirement-to-test traceability matrix](https://github.com/shadow9-1-1/Tarteeb/issues/103)

### M4 · Week 15 · Demonstration

- [ ] [#104 — Fictional demo dataset and offline demonstration backup](https://github.com/shadow9-1-1/Tarteeb/issues/104)

## Related CI, security and delivery issues

### M2

- [ ] [#5 — Automated Flutter quality checks in GitHub Actions](https://github.com/shadow9-1-1/Tarteeb/issues/5)
- [ ] [#15 — Firestore security rules and emulator tests](https://github.com/shadow9-1-1/Tarteeb/issues/15)

### M3

- [ ] [#18 — Privacy-safe diagnostics without Firebase Analytics](https://github.com/shadow9-1-1/Tarteeb/issues/18)
- [ ] [#19 — App icon, splash and visual polish](https://github.com/shadow9-1-1/Tarteeb/issues/19)
- [ ] [#20 — Rendering, startup and query performance](https://github.com/shadow9-1-1/Tarteeb/issues/20)
- [ ] [#21 — Signed installable Android release APK](https://github.com/shadow9-1-1/Tarteeb/issues/21)
- [ ] [#22 — Final 3–5 page technical report](https://github.com/shadow9-1-1/Tarteeb/issues/22)

### M4

- [ ] [#23 — Live demonstration and slides](https://github.com/shadow9-1-1/Tarteeb/issues/23)

Earlier foundation dependencies:
[repository/PR conventions #3](https://github.com/shadow9-1-1/Tarteeb/issues/3),
[environments #2](https://github.com/shadow9-1-1/Tarteeb/issues/2),
[Firebase setup #4](https://github.com/shadow9-1-1/Tarteeb/issues/4),
[Phase 1 plan #13](https://github.com/shadow9-1-1/Tarteeb/issues/13),
[schema #14](https://github.com/shadow9-1-1/Tarteeb/issues/14), and
[repository/error conventions #17](https://github.com/shadow9-1-1/Tarteeb/issues/17).

## Integration paths and release gates

Inspected source baseline: [a84f537](https://github.com/shadow9-1-1/Tarteeb/commit/a84f537b56eeef85f824f2c0b747d140486591ff).
Coordinate product acceptance with [Shared Platform #24](https://github.com/shadow9-1-1/Tarteeb/issues/24),
[Campus #25](https://github.com/shadow9-1-1/Tarteeb/issues/25),
[Personal #26](https://github.com/shadow9-1-1/Tarteeb/issues/26) and
[Smart Planning #27](https://github.com/shadow9-1-1/Tarteeb/issues/27).
Their documented integration gaps remain prerequisites to full release testing.

| Area / issues | Existing path and evidence | Remaining acceptance gate |
| --- | --- | --- |
| CI — #3, #5, #15 | `.github/workflows/firestore-security.yml` runs the locked Node rules suite on relevant paths and manual dispatch; one hosted push run succeeded | Add pinned Flutter format/analyze/test checks and demonstrate a failing change fails CI and a clean change passes. Agree and configure required checks/review policy; current `main` is unprotected. The path-filtered rules workflow is not general Flutter CI. |
| E2E and feature reliability — #95–#99 | Unit/widget suites plus native Firebase initialization, schema/repository and settings-restart tests exist | Test real signup/login → mode → task CRUD/persistence → logout from a clean state. Add Campus/Personal scenarios, notifications, holiday fallback, timer/DST and duplicate-log cases as their features become integrated. |
| Privacy/security — #15, #18, #101 | Owner-bound store, strict codecs/rules, sanitized errors and historical credential-pattern checks exist | Audit every newly added collection and logging path; verify cross-user isolation and account changes, deletion behavior and permissions. Record live rules rollout separately from emulator testing. Diagnostics must exclude passwords, emails and notes. |
| Accessibility/performance — #19, #20, #100 | Theme/layout/widget tests and offline rendered previews cover small/large layouts and enlarged text | Complete the device/OS matrix, screen-reader/manual interaction checks, installed icon/splash review and measured startup/render/query performance. No target-device under-3-second result is established here. |
| Packaging — #21, #102 | Android flavors and private release-signing instructions exist; earlier debug builds/Firebase initialization were verified | Produce the signed production APK, verify signature/package/version and fresh install, record artifact location/checksum and run release smoke tests on that exact artifact. Debug success or an unsigned APK is insufficient. |
| Traceability/report — #22, #103 | Four product epic inventories and dated verification documents exist | Build the full 66 FR / 16 NFR matrix with owning issue, acceptance evidence and shipped/deferred rationale; make the 3–5 page report match the tested release. Epic inventories are partial evidence indexes. |
| Demo — #23, #104 | Fictional offline dashboard fixtures and widget screenshots exist | Seed repeatable integrated demo records, rehearse API failure and the full user journey, record an offline backup and assign presenter segments. A screenshot is not a release rehearsal. |

## Milestone risks and coordination decisions

Recorded on 2026-11-30. Owners/reviewers and calendar due dates remain unassigned
in this tracker; record them on the relevant child issues. Week labels alone do
not establish calendar lateness. Required resolutions below do not silently
change child milestones or declare existing tests sufficient.

| Milestone / risk | Decision or required resolution | Tracking |
| --- | --- | --- |
| M2: quality gates can be bypassed | General Flutter CI is absent and `main` is unprotected. Implement #5, name stable checks and agree review/merge enforcement with #3. Account for path-filtered workflows when selecting required checks. | #3, #5, #15 |
| M2: foundational tests could be counted as full E2E | Repository tests use isolated clients and demo screens use in-memory tasks. Require the actual authenticated app journey and persistent results; do not close #95 from schema or route-guard tests alone. | #24, #95 |
| M2: notification/holiday features are not integrated | Coordinate #97 with notification implementation and #98 with the missing holiday client. Prove permission denial/API failure leaves task flows usable; distinguish service outage from unsupported offline durable writes. | #41, #92, #97, #98 |
| M2/M3: emulator rules differ from live deployment | Existing docs report deployed deny-all rules pending rollout. A passing security workflow proves that tested source revision, not live-project behavior. Record reviewed deployment and intended-environment verification before claiming integrated readiness. | #15, #46, #101 |
| M3: caches/performance expectations differ | #20 requires a cached dashboard usable in under 3 seconds, while current repositories require server reads and reject cached snapshots as current. Agree the cache/freshness UX and measure on the target device; do not claim the target from mocked data. | #17, #20 |
| M3: functional blockers prevent broad smoke coverage | Resolve authentication/persistence, habit logs, calendar/timer and integration gaps tracked in product epics before release sign-off. Use targeted tests during work, then run the required suite on the release candidate. | #24–#27, #95–#99, #102 |
| M3: UI renders are not device accessibility evidence | Preserve useful layout tests, then record real interaction/semantics checks and device sizes. Localization readiness does not certify the Future Arabic/RTL feature. | #19, #52, #100 |
| M3: signed artifact and review trail are missing | No GitHub Releases or PRs were returned. Signed release signing/install verification is not established by current docs. Link the actual signed APK and tested commit, reviewed PRs and a team-approved smoke checklist. | #21, #102, #103 |
| M3: summary counts could hide untested requirements | Map each FR/NFR separately, identify incomplete/deferred items and link exact evidence. Test counts and open issues with implemented foundations do not establish acceptance. | #22, #103 |
| M4: fixed fixtures omit real demo flows | Rehearse mode choice, Campus assignment, Personal habit/task, timer and reminders on the chosen build; use fictional accounts and a clearly identified offline fallback. | #23, #104 |

## Related tests, verification and pull requests

Source links pin evidence to the inspected baseline. Historical local results
below come from verification documents and were not rerun for this documentation
change. Hosted CI status was read from GitHub; no new run was dispatched. Test
counts from different historical suites must not be added into a release total.
Every child still needs reviewed PR evidence.

| Issues | Evidence | Observed result and limits | PR |
| --- | --- | --- | --- |
| #15, #101 | [Hosted security run](https://github.com/shadow9-1-1/Tarteeb/actions/runs/46411245151), [rules test source](https://github.com/shadow9-1-1/Tarteeb/blob/a84f537b56eeef85f824f2c0b747d140486591ff/TheCode/test/firestore_rules/security.test.mjs), [security verification](https://github.com/shadow9-1-1/Tarteeb/blob/a84f537b56eeef85f824f2c0b747d140486591ff/TheCode/docs/firestore-security.md) | Hosted `rules` job and `npm test` succeeded on 2026-11-30 for commit `5858dc5bd061082b7335a4fe3aaceb6071e170d4`; historical local run records 43 tests passing. The older document's unobserved-CI note is superseded by this run. No live deployment or whole-app privacy audit implied. | Pending |
| #95, #96, #101 | [Android schema/repository tests](https://github.com/shadow9-1-1/Tarteeb/blob/a84f537b56eeef85f824f2c0b747d140486591ff/TheCode/integration_test/firestore_schema_test.dart), [repository/feedback verification](https://github.com/shadow9-1-1/Tarteeb/blob/a84f537b56eeef85f824f2c0b747d140486591ff/TheCode/docs/repository-conventions.md) | Historical 162 unit/widget and 8 Android integration tests passed, plus analyze/format checks. Owner isolation and acknowledged writes are covered; full account/task UI E2E and missing feature scenarios are not. | Pending |
| #95, #99 | [Settings restart test](https://github.com/shadow9-1-1/Tarteeb/blob/a84f537b56eeef85f824f2c0b747d140486591ff/TheCode/integration_test/settings_persistence_test.dart), [settings verification](https://github.com/shadow9-1-1/Tarteeb/blob/a84f537b56eeef85f824f2c0b747d140486591ff/TheCode/docs/settings.md), [schema codec tests](https://github.com/shadow9-1-1/Tarteeb/blob/a84f537b56eeef85f824f2c0b747d140486591ff/TheCode/test/features/shared/planning/data/document_codec_test.dart) | Device-local preference restart and date/time model validation have evidence; neither proves a running timer resumes correctly or habit/focus logs cannot duplicate. | Pending |
| #100 | [Theme/accessibility tests](https://github.com/shadow9-1-1/Tarteeb/blob/a84f537b56eeef85f824f2c0b747d140486591ff/TheCode/test/app/theme_accessibility_test.dart), [Campus tests](https://github.com/shadow9-1-1/Tarteeb/blob/a84f537b56eeef85f824f2c0b747d140486591ff/TheCode/test/app/campus_test.dart), [Personal tests](https://github.com/shadow9-1-1/Tarteeb/blob/a84f537b56eeef85f824f2c0b747d140486591ff/TheCode/test/app/personal_test.dart), [design-system verification](https://github.com/shadow9-1-1/Tarteeb/blob/a84f537b56eeef85f824f2c0b747d140486591ff/TheCode/docs/design-system.md) | Automated layout/theme/semantics coverage and offline widget renders exist. Record the final device matrix and manual accessibility checks for the integrated build. | Pending |
| #21, #102 | [Firebase verification](https://github.com/shadow9-1-1/Tarteeb/blob/a84f537b56eeef85f824f2c0b747d140486591ff/TheCode/docs/firebase-verification.md), [environment/signing instructions](https://github.com/shadow9-1-1/Tarteeb/blob/a84f537b56eeef85f824f2c0b747d140486591ff/TheCode/docs/environments.md) | Debug builds and Firebase initialization have historical evidence; live Firestore checks expected permission denial. Signed production APK, fresh-install release smoke and team sign-off remain unverified. | Pending |
| #5, #18–#20, #22–#23, #97–#98, #103–#104 | No complete acceptance evidence linked | General CI, diagnostics audit, installed polish, performance measurements, report, notifications, holiday failures, complete traceability and integrated demo evidence remain outstanding. | Pending |

For every accepted child, add the reviewed PR URL, tested commit, command/run
result, device/OS where applicable and artifact/screenshot/video link. Tie #102
to the exact signed APK, with version, checksum and known defects. Record current
requirements in #103 with explicit shipped/deferred status and rationale.

## Release and demo readiness gate

Current disposition: foundation tests and one hosted security workflow have
evidence; integrated release/demo readiness is **not confirmed**. This review
did not run application tests, builds, deployments or a demo.

- [ ] M2: demonstrate required Flutter CI behavior and an agreed merge policy; link security CI and emulator results to the reviewed source (#3, #5, #15).
- [ ] M2: pass clean-state signup/login, mode selection, task CRUD/persistence and logout; test denied notifications and holiday API failures without disabling task flows (#95, #97, #98).
- [ ] M3: pass Campus/Personal scenarios and timezone/DST/timer/duplicate-log cases; complete owner-isolation and privacy checks for all shipped collections (#96, #99, #101).
- [ ] M3: record target-device performance, accessible layouts/interactions, installed branding and safe diagnostics (#18–#20, #100).
- [ ] M3: produce and verify the signed production APK, run the device/OS smoke checklist on that artifact, triage defects and obtain team sign-off with no blocking P0/P1 defects (#21, #102).
- [ ] M3: link reviewed PRs and requirement-level evidence, record agreed deferrals, and deliver the final report matching the tested build (#22, #103).
- [ ] M4: rehearse mode choice, Campus assignment, Personal habit/task, timer and reminders; confirm fictional records, API-failure fallback, backup recording, slides and presenter segments (#23, #104).
- [ ] Keep Future features outside semester gates unless explicitly rescheduled; sign off this epic only when milestone-critical child criteria and linked PR/test evidence are complete.
