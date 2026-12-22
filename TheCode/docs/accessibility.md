# Accessibility and localization checks (#100)

## What the tests check

The same scenario runs in Flutter widget tests and in the Android development
app. It uses a demo session, a fixed clock and in-memory preferences. No account,
Firebase project or notification permission is required.

- Switch to English or Arabic and verify the reading direction. Check the
  language, summary and sign-out actions in the app bar.
- Open Campus tasks in English and Personal tasks in Arabic. Start a task,
  reach the date chooser and cancel action, enter a mixed-script title and
  submit the form.
- Reach Go to date and Today in the calendar, then start, pause, resume and
  finish a focus session. Verify localized timer status changes.
- Scroll each priority action into view. Check the full button and its text
  against the viewport and button bounds, check for truncation and verify that
  the enabled control has a tap action and a matching accessible name. Apply
  Flutter's labeled-target and Android 48 dp guidelines to the semantics tree.

The host checks also exercise sign-in validation, rendered button contrast,
the light and dark theme color pairs, date-only values, midnight, noon, late
evening and the 24-hour clock preference. Text color pairs must reach 4.5:1.
The tested non-text outlines and indicators must reach 3:1.

## Repeat the checks

Run from `TheCode`. Use a disposable Android emulator with the screen unlocked.
Flutter installs and removes the development app. The PowerShell script saves
and restores the display size, density, font scale and night mode. Run the
host and device suites separately.

```powershell
flutter test --no-pub test/app/priority_controls_test.dart test/app/theme_accessibility_test.dart test/app/language_test.dart test/core/l10n test/core/theme/app_theme_test.dart test/features/shared/authentication/sign_in_screen_test.dart test/features/campus/upcoming_exams_widget_test.dart test/features/shared/settings/language_test.dart
./tool/verify_accessibility.ps1 -Device emulator-5554
```

The Android test checks the actual window width, effective text scaling and
theme. It runs with Android's font scale set to 2.0. Android can apply scaling
nonlinearly, so the test also checks that a 14 sp label grows by at least 50%.

| Android display profile | Logical size | Density | Theme | Languages |
| --- | --- | --- | --- | --- |
| Phone, 640 × 1136 px | 320 × 568 dp | 320 dpi | Dark | English, Arabic |
| Tablet, 1200 × 1800 px | 800 × 1200 dp | 240 dpi | Dark | English, Arabic |

On 2026-12-23, all four Android scenarios passed on the API 37 emulator
`Medium_Phone_API_37.0` using the two display profiles above. No checked
priority button or label was clipped after scrolling into view. The original
display, font and night settings were verified after the run.

## Manual follow-up

On a physical device, enable TalkBack and swipe through the same actions.
Check the spoken order, focus after validation, and whether status changes
are announced without reading every countdown tick. Automated semantics
checks cannot verify speech output or user experience with a screen reader.
