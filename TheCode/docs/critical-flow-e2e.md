# Critical Android end-to-end flow

Run from `TheCode/` with the pinned Flutter SDK, Android SDK, Firebase CLI and
Java installed. Start an Android emulator and wait until it has finished booting:

```powershell
flutter emulators --launch Medium_Phone_API_37.0
firebase emulators:exec --only auth,firestore --project demo-tarteeb "powershell -NoProfile -ExecutionPolicy Bypass -File tool/verify_critical_flow.ps1 -Device emulator-5554"
```

The command must exit successfully for acceptance. It runs three ordered phases
of `integration_test/critical_flow_test.dart` in separate Android processes:

1. **Write:** register through the sign-in screen's signup link, select Campus,
   seed one fixed sentinel task in each mode, then create, edit and complete a
   task through the UI in each mode. Assert server acknowledgements, unchanged
   sentinels and mode isolation. Finish in Personal.
2. **Read:** restore native Auth and the last mode after a force-stop/relaunch,
   without logging in or reseeding. Verify both modes' tasks and completion
   state. Log out, assert protected-route access is blocked, log in through the
   UI, compare server records exactly, verify the lists again, then log out.
3. **Signed out:** relaunch again and assert native Auth remains signed out and
   both protected task lists redirect to sign-in.

Both detail and edit deep links using a task ID from the other mode must show
`Task not found`. The normal flow uses visible mode selectors, task list links,
forms and status controls. Direct router navigation is limited to entry and
negative deep-link checks. No repository/provider replacements are installed.
Firestore disk caching is disabled by the existing emulator bootstrap; backend
assertions additionally request `Source.server`.

## Isolation and repeatability

This suite exclusively uses the synthetic Firebase project `demo-tarteeb`.
It requires no Firebase account, cloud project provisioning or service-account
key. Live and disabled Firebase modes are rejected by the Dart test. The runner
also checks the CLI project and exact loopback endpoints before any reset.

The runner **clears all Auth accounts and Firestore documents in the local
`demo-tarteeb` emulators**, and clears `com.tarteeb.tarteeb.dev` application data
on the selected Android emulator before the first phase. Do not run alongside
other tests or manual sessions using that disposable project/package. Production
and cloud development Firebase are never contacted. Auth `9099` and Firestore
`8085` must be free before starting the command.

Fixtures in `integration_test/support/critical_flow_fixtures.dart` use a fixed
fictional email, password, sentinel IDs, task titles and notes. There are no
wall-clock suffixes or random fixture values. Native signup UIDs, UI-created
task IDs and server audit timestamps intentionally remain backend-generated;
tests locate tasks by fixed titles and assert identity/creation time preservation
during edits. No assertion depends on today's date or task ordering.

`--no-uninstall` retains native Auth between phases. The runner force-stops the
development app after each phase, aborts on any failed phase, and clears the
backend in `finally`, including after assertion failures. A subsequent run starts
clean even after interruption. Individual phases are not standalone tests; use
the runner so they receive the required state.

The reset endpoints are the Firebase Emulator Suite's documented
[Firestore database reset](https://firebase.google.com/docs/emulator-suite/connect_firestore#clear_your_database_between_tests)
and [Auth emulator REST API](https://firebase.google.com/docs/emulator-suite/connect_auth#non-interactive_testing).

## Verification

Verified on 2026-12-04 (Africa/Cairo), Windows host, Android emulator
`Medium_Phone_API_37.0` / `emulator-5554`, Android 17 (API 37):

| Check | Result |
| --- | --- |
| Clean-state signup, mode selection, both task lifecycles and isolation | Passed (36s test execution) |
| Process restart, persistence, logout/login and repeated isolation checks | Passed (20s) |
| Signed-out process restart and both protected-route guards | Passed (2s) |
| Full runner, including backend cleanup | Exit code 0 |
| Static analysis of the new test and fixtures | No issues |
| Dart formatting and `git diff --check` | Passed |

Build/install time is separate from test execution. These results cover the
local Firebase Emulator Suite with the committed security rules; they do not
claim a run against cloud Firebase or a physical device.
