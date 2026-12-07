# Privacy-safe diagnostics and failure recovery

Milestone 3 / backlog issue 018. Application diagnostics use local development
console output only. Firebase Analytics and Crashlytics are not dependencies;
there is no telemetry endpoint, diagnostic file, identifier, or automatic upload.

## Output policy

`AppDiagnostics.record` accepts only `DiagnosticEvent`, `FailureKind`, and a
boolean indicating an uncertain write. `kDebugMode` gates output, so profile and
release builds emit no application diagnostic lines. Example:

```text
[tarteeb] event=repositoryWrite failure=network writeMayHaveCommitted=true
```

Sensitive fields are masked by omission, rather than partial replacement or
hashing. The logger cannot accept arbitrary strings, maps, exceptions or stacks.
Passwords, emails, notes, task titles, profile names, owner/document IDs, tokens,
URLs, Firestore paths, request/response bodies, configuration and widget trees
never enter its output. Unknown SDK codes become `unknown`; they are not echoed.
Do not add context fields or concatenate an exception into a log message.

Instrumented boundaries include startup, repository mapping/loading, Firebase
sign-in/registration/session restoration, password reset, holiday fallback,
Flutter framework failures and uncaught root-isolate asynchronous errors.
An operation can cross more than one boundary, so these lines are diagnostic
breadcrumbs, not counts of distinct incidents. Successful operations are not
tracked. Password-reset responses for absent or disabled accounts take the same
silent success path, retaining the existing neutral confirmation.

Bootstrap installs safe Flutter and platform handlers before Firebase
initialization. They do not forward raw errors to the default console handler.
The build-error fallback also uses fixed recovery text. A dismissible, accessible
banner covers unexpected runtime failures while leaving the current screen in
place. No failure automatically resubmits a write or clears a draft.

This policy covers application-owned Dart diagnostics. Native SDK, operating
system, emulator, debugger and CLI output are separate sources and are not
sanitized by the Dart logger. Use fictional accounts and records for device
diagnosis; do not attach complete logcat/emulator logs or private screenshots to
issues. Worker isolates, if introduced, need their own safe error boundary.

## Standard feedback and recovery

Repository screens share `repositoryReadMessage` / `repositoryWriteMessage`.
Authentication uses reviewed fixed messages and shared validation, connection,
throttling and session copy. Backend exception messages never become feedback.
Feature-specific messages remain where recovery differs (for example, checking
the inbox after an uncertain password-reset request).

| Failure | Feedback and recovery |
| --- | --- |
| Network or slow read | Check the connection, then select Retry. The request returns to loading; stale results are not labeled current. |
| Expired session | Sign in again. Retry the intended action only after authentication. Drafts remain while the editor stays mounted; leaving the route or restarting can discard unsaved edits. |
| Permission denied | Explain the missing access. Do not offer a network retry or relax Firestore rules. Contact support if access should be permitted. |
| Missing or changed record | Refresh/reload and review the current record before editing again. |
| Invalid stored data | Show a safe message and contact support; do not expose the rejected payload. |
| Invalid input or credentials | Show field guidance or the neutral incorrect-credentials message. Correct the input and submit again. |
| Too many authentication/reset attempts | Wait before retrying. No automatic retry loop. |
| Unconfirmed save | Keep the draft. Reconnect and inspect the record before retrying; the server may have committed it. Reuse the existing record ID. Never replay automatically. |
| Reset network/timeout | Check connection, inbox and spam folder before sending another request. A Dart timeout releases the pending UI state and uses the same recovery guidance. |
| Holidays unavailable | Show labeled cached dates when available, or unavailable feedback. Retry the lookup without discarding the task draft. |
| Invalid build configuration | Ask the app team to correct the build configuration. Retrying a task cannot fix this. |
| Temporary startup failure | Check the connection and restart. Contact support if startup still fails. |
| Unexpected runtime failure | Reopen the screen; restart if it persists. Check the last change before retrying. Dismissing the banner acknowledges it; it does not confirm the action succeeded. |

For a reproducible report, include the app version/build mode, operation name,
fixed diagnostic line and steps using fictional data. Inspect permissions and
configuration locally; never request a password, reset token or copied record.

## Verification

Verified on 2026-12-07 (Africa/Cairo), Windows, with the pinned Flutter SDK:

- Formatting: 318 Dart files checked, no changes required.
- Static analysis: no issues, with fatal warnings and infos enabled.
- Full unit/widget run: 588 passed; one startup-test handler cleanup failure
  was corrected. All four cases in `test/app/app_test.dart` then passed on rerun,
  including the previously failing small-screen navigation case. The full suite
  was not repeated after this test-only correction.
- All six new privacy/runtime tests and both diagnostics policy tests passed.
- Both 390 x 844 offline recovery renders passed and were visually inspected.
- Device/native SDK and profile/release runtime checks were not run.

Automated coverage in `test/core/diagnostics/privacy_diagnostics_test.dart`
injects synthetic emails, passwords, notes, IDs, tokens, SDK messages/codes,
exception context and stacks. It also uses an exception whose `toString` throws,
proving the exercised boundaries do not need to format the original exception.
Tests cover uncertain writes, reset recovery and neutral account-existence
responses, both runtime handlers, banner dismissal and startup messages.

`test/architecture/diagnostics_policy_test.dart` guards against direct Dart
printing/logging outside the reviewed boundary and against Analytics/Crashlytics
dependencies. This is a regression guard, not a complete static security audit.
Existing repository-feedback tests cover Retry, permission failures, draft
retention and acknowledged writes; authentication/reset suites cover fixed copy.

Run from `TheCode/`:

```sh
dart format --output=none --set-exit-if-changed lib test integration_test tool
flutter analyze --no-pub --fatal-infos --fatal-warnings
flutter test --no-pub
```

Offline widget renders (fictional demo data, not device captures):

- [Unexpected runtime recovery](screenshots/diagnostics-runtime-recovery.png)
- [Startup recovery](screenshots/diagnostics-startup-recovery.png)

Reproduce the renders:

```sh
flutter test --no-pub tool/capture_screenshots.dart --dart-define=DIAGNOSTICS_SCREENSHOTS=true --dart-define=SCREENSHOT_FONT=<flutter-sdk>/bin/cache/artifacts/material_fonts/roboto-regular.ttf
```

Device follow-up: use an emulator with fictional records, interrupt connectivity
during a read/save, verify Retry/draft preservation, then inspect only application
`[tarteeb]` lines. Check startup and runtime guidance on a small screen. Verify
that profile/release builds emit no `[tarteeb]` diagnostic lines. Native SDK logs
and device behavior have not been certified by the offline widget tests.

See [repository conventions](repository-conventions.md) and
[feedback states](feedback-states.md) for the broader recovery contracts.
