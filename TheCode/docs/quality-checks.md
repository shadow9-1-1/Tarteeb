# Pull-request quality checks

Workflow: [Flutter quality checks](../../.github/workflows/flutter-quality.yml).
Its single job reports the stable status check **`Flutter quality`**. It runs
on all pull requests, pushes to `main`/`develop`, merge-queue requests and manual
dispatch. There are no path filters or draft-PR exclusions.

The Ubuntu 24.04 job installs the exact stable Flutter release from
[`TheCode/.fvmrc`](../.fvmrc), currently Flutter 3.47.6 / Dart 3.13.5. CI and local
FVM users share this pin. Actions are pinned to full commit hashes. The job has
read-only repository access, no secrets or Firebase credentials, a 20-minute
timeout, and cancels superseded runs for the same ref.

Every command runs in `TheCode/`, in this order:

| Step | Command | Failure behavior |
| --- | --- | --- |
| Locked dependencies | `flutter pub get --enforce-lockfile` | Fails on an inconsistent lockfile/resolution |
| Formatter | `dart format --output=none --set-exit-if-changed lib test integration_test tool` | Fails if any checked Dart file needs formatting; never rewrites source |
| Static analysis | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | Errors, warnings and lint info fail the job |
| Unit/widget tests | `flutter test --no-pub --reporter expanded --concurrency=4` | Any failing test fails the job |

Steps use normal fail-fast behavior: there is no `continue-on-error`, ignored
exit code or success-only wrapper. Later steps may be skipped after a failure,
but the **job is failed**, not successful. Formatter/analysis cover device test
sources too; the test command runs `test/` and does not launch an Android
emulator. Native integration tests and the existing Firestore security workflow
remain separate checks. CI runs up to four test suites in parallel. On machines
with limited memory, omit `--concurrency=4` to use the sequential default in
`dart_test.yaml`.

## Required status check

The workflow publishes a result; enforcing it for merges is a repository
ruleset/branch-protection setting. This change does not modify GitHub settings.

After the workflow has reported a result on GitHub:

1. Open repository **Settings → Rules → Rulesets** (or **Branches → branch
   protection**) and target `main` and `develop`, or the actual protected base
   branches used by the team.
2. Enable **Require status checks to pass before merging** and select the exact
   check **`Flutter quality`**, with **GitHub Actions** as its source when offered.
   `Flutter quality checks` is the workflow title, not a second required check;
   formatter/analyzer/test step names are not separate checks.
3. Enable **Require branches to be up to date before merging** if not using a
   merge queue. The workflow also handles `merge_group` for a merge queue.
4. For enforcement without exceptions, apply the rule to administrators and
   avoid bypass allowances. Save/activate the rule and confirm an intentionally
   failing PR cannot merge; then fix it and confirm the check turns green.

Keep the job name unique and stable. Renaming it requires updating the rule.
The existing `Firestore security rules` workflow is path-filtered; making its
`rules` job universally required can leave unrelated PRs waiting for a check
that never runs. Do not use it as a substitute for this all-PR Flutter gate.
Fork PRs need no secrets; GitHub may require a maintainer to approve the first
workflow run according to repository policy.

See GitHub's [required status checks](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches#require-status-checks-before-merging)
and [merge-group trigger](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#merge_group).
The setup action documents [reading the SDK version from FVM configuration](https://github.com/subosito/flutter-action#use-version-from-pubspecyaml-or-fvm-config).

## Reproduce locally

From the repository root, with the pinned SDK on PATH:

```sh
cd TheCode
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test integration_test tool
flutter analyze --no-pub --fatal-infos --fatal-warnings
flutter test --no-pub --reporter expanded --concurrency=4
```

To fix formatting, run `dart format lib test integration_test tool`, inspect the
diff, and rerun the checks. For a deliberate gate smoke test, use a disposable
branch: misformat a Dart file and observe the formatting step fail, then restore
it and introduce a failing test to observe the test step fail. Remove both
deliberate defects before requesting review. Do not weaken the workflow to make
a failing branch green.

## Verification

Verified on 2026-12-04 (Africa/Cairo), Windows, Flutter 3.47.6 / Dart 3.13.5:

| Check | Result |
| --- | --- |
| Locked dependency install | Passed; lockfile unchanged |
| Formatter | 313 Dart files checked; no changes needed |
| Full static analysis, fatal infos/warnings | No issues |
| Full unit/widget suite | 581 tests passed (2m 52s test execution) |
| Workflow syntax/expressions | actionlint 1.7.7 passed |
| Deliberately unformatted temporary file | Formatter exited 1; file hash unchanged |
| Deliberately failing temporary assertion | Test command exited 1 with the expected assertion failure |

Failure probes were isolated in an ignored `build/` directory and removed after
verification; no intentional defect remains in source. Actionlint ran with its
optional external shellcheck/pyflakes integrations disabled; the workflow run
steps contain only direct Flutter/Dart commands.

Hosted Ubuntu execution and merge protection require the workflow to be pushed
to GitHub and the repository rule to be enabled; neither is implied by these
local results. No workflow was dispatched or branch rule changed during this
verification.
