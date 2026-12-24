# Release branding and restrained motion

Tarteeb uses a checked first row followed by two ordered rows: a simple mark for
campus and personal planning. The Action Blue background (`#0066CC`) matches the primary
buttons. The white strokes have 5.57:1 contrast against it.

![Tarteeb icon](screenshots/brand-icon.png)

## Native and web assets

- Android: legacy density PNGs, adaptive foreground/background resources for
  API 26+, a monochrome layer for themed icons on API 33+, and the same resources
  for development and production. The manifest points both launcher icon fields
  at the adaptive resource. The artwork stays within the adaptive safe area.
- Android splash: a centered static mark, light/dark backgrounds, and explicit
  API 31+ system splash resources. Older Android uses a centered vector layer.
  There is no splash animation, extra activity, minimum display timer or
  artificial startup delay. The OS controls its own launch/exit transition.
- iOS: all 19 AppIcon catalog entries are generated with their declared pixel
  dimensions and opaque RGB pixels, including the 1024px store icon. The static
  LaunchScreen uses 1x/2x/3x artwork and a light/dark background color asset.
- Web: favicon, regular and maskable install icons, app name, description and
  theme/background metadata replace Flutter's template branding.
- Flutter: onboarding headers and the guarded startup screen use the same mark.

Android's system splash behavior follows the
[Android splash screen guidance](https://developer.android.com/develop/ui/views/launch/splash-screen).
Launcher masks vary by device; do not pre-mask the opaque iOS/store icon.

The geometry and colors are authored in `tool/generate_brand_assets.py`. It
generates the SVG source preview, platform resources and PNGs without downloading
artwork. Regenerate using Python and Pillow 12.0.0:

```sh
python -m pip install Pillow==12.0.0
python tool/generate_brand_assets.py
```

Only regeneration needs Pillow; it adds no application dependency. Commit the
generated resources so builds do not require Python. The app bundles the launcher mark, the
separate generated planner artwork for the welcome screen and the Inter font.
Regenerating the launcher does not change the planner artwork.

## Motion behavior

| Interaction | Normal motion | Reduced motion |
| --- | --- | --- |
| Route push/pop | 200ms ease-out fade | Destination rendered directly |
| Campus/Personal switch | 200ms fade of the active branch | Immediate change |
| Navigation indicator | 200ms Material transition | Zero duration |
| Acknowledged completion/success | 160ms fade, no size animation | Immediately visible |
| Button content on press | 110ms scale to 95% | Immediate, no scale |
| Theme change | Immediate | Immediate |
| Native splash artwork | Static | Static |

The app reads the system's
[MediaQuery.disableAnimations](https://api.flutter.dev/flutter/widgets/MediaQueryData/disableAnimations.html)
setting. A change during an app-controlled fade stops it at the visible end
state. Rebuilding the same state does not replay feedback. Button press feedback preserves the hit area and layout.
Existing functional loading indicators and platform-owned effects remain.

The stateful navigation shell still owns each branch. Fading it never creates a
second navigator or replaces its subtree, so drafts, scroll positions and branch
history remain intact. Success appears only after the existing repository
acknowledgement; pending or failed writes never trigger a success animation.
Success text, icon and dismiss action all use the matching Material color role.

## Checks and previews

Verified on 2026-12-07 (Africa/Cairo), Windows, Flutter 3.47.6 / Dart 3.13.5:

| Check | Result |
| --- | --- |
| Formatting | 321 Dart files, no changes required |
| Static analysis | No issues; fatal warnings/infos enabled |
| Full unit/widget suite | All 595 tests passed |
| Offline visual renders | Four light/dark welcome/completion renders inspected |
| Android build/install | Development debug APK built and installed on API 37 |
| Installed native branding | Adaptive icon and light/dark cold-start splash inspected |
| iOS catalog validation | All 19 entries have correct dimensions and opaque RGB icons |
| Asset regeneration | Shared source/splash assets reproduced byte-for-byte |

Reduced-motion checks are automated widget tests; physical-device motion and
frame timing were not profiled. No signed store build or iOS build was produced.

`test/core/theme/app_motion_test.dart` checks stable layout bounds, one-shot
feedback, state retention and reduced-motion behavior, including changing the
setting during an animation. Contrast checks cover both Material themes and the
brand palette. Existing tests exercise actual mode switching, saved scroll
positions, pending/failed completion and 1x–3x text at small/landscape sizes.

From `TheCode/`:

```sh
dart format --output=none --set-exit-if-changed lib test integration_test tool
flutter analyze --no-pub --fatal-infos --fatal-warnings
flutter test --no-pub
flutter build apk --debug --flavor development --dart-define-from-file=config/development.json --no-pub
```

Offline widget previews use fictional data:

- [Welcome, light](screenshots/brand-welcome-light.png) / [dark](screenshots/brand-welcome-dark.png)
- [Acknowledged completion, light](screenshots/brand-completion-light.png) / [dark](screenshots/brand-completion-dark.png)

Earlier Android evidence (API 37 emulator, development debug APK, 2026-12-07) predates the blue palette.

- [Installed adaptive icon in Android App info](screenshots/brand-android-installed.png)
- [Cold-start system splash, light](screenshots/brand-android-splash-light.png) / [dark](screenshots/brand-android-splash-dark.png)

The APK built successfully and installed using `adb install -r`; both recorded
starts reported `LaunchState: COLD`. Splash captures are unmodified video frames,
with no extra delay added to the app. This verifies packaged native resources,
not release performance: the emulator used software rendering and a debug build.
The read-only emulator was stopped after verification, preserving its base data.

Reproduce them with:

```sh
flutter test --no-pub tool/capture_screenshots.dart --dart-define=BRANDING_SCREENSHOTS=true --dart-define=SCREENSHOT_FONT=<flutter-sdk>/bin/cache/artifacts/material_fonts/roboto-regular.ttf
```

For device checks, install the development APK, inspect its icon in the launcher,
then cold-launch in light and dark mode. Enable Android's Remove animations
accessibility setting and switch modes/complete a fictional task: feedback should
be immediate and persistent, with no replay on unrelated rebuilds. Test the same
flow with motion enabled. Do not introduce a delay merely to make the splash
easier to capture. Release signing and live Firebase configuration follow
[environment setup](environments.md); a debug APK is not a store release.

iOS assets require a Mac/Xcode build and device check before release. Legacy
Android splash and alternate launcher masks also require their respective
devices; static resource and PNG validation do not replace those checks.
