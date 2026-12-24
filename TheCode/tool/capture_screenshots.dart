import 'package:tarteeb/features/personal/data/in_memory_personal_repository.dart';
import 'package:tarteeb/features/personal/application/project_providers.dart';

// Offline widget renders, not device/browser screenshots or golden assertions.
// flutter test tool/capture_screenshots.dart \
//   --dart-define=SCREENSHOT_FONT=<flutter-sdk>/bin/cache/artifacts/material_fonts/roboto-regular.ttf
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/core/theme/app_theme.dart';
import 'package:tarteeb/features/onboarding/presentation/welcome_screen.dart';
import 'package:tarteeb/core/diagnostics/runtime_error_boundary.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/demo_tasks.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/features/campus/application/campus_providers.dart';
import 'package:tarteeb/features/campus/domain/campus_data.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_repository.dart';

import '../test/support/task_repository.dart';

import '../test/support/navigation.dart';

class _PendingRepository extends ReadOnlyTaskRepository {
  final result = Completer<List<Task>>();

  @override
  Future<List<Task>> fetchTasks(TaskMode mode) => result.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    const fontPath = String.fromEnvironment('SCREENSHOT_FONT');
    if (fontPath.isEmpty) {
      throw ArgumentError(
        'Pass SCREENSHOT_FONT pointing to a local Roboto TTF.',
      );
    }
    final font = FontLoader('Roboto')
      ..addFont(
        File(fontPath)
            .readAsBytes()
            .then((bytes) => ByteData.sublistView(bytes)),
      );
    await font.load();
    final inter = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter.ttf'));
    await inter.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });

  testWidgets('capture architecture starter states offline', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final boundaryKey = GlobalKey();

    Future<void> mount(
      TaskRepository repository, {
      ThemeMode themeMode = ThemeMode.system,
    }) async => tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: ProviderScope(
          key: ObjectKey(repository),
          overrides: [taskRepositoryProvider.overrideWithValue(repository)],
          child: TarteebApp(
            themeMode: themeMode,
            initialLocation: '/campus/tasks',
            navigation: await readyNavigation(),
          ),
        ),
      ),
    );

    Future<void> capture(String name) async {
      final images = tester.widgetList<Image>(find.byType(Image)).toList();
      if (images.isNotEmpty) {
        await tester.runAsync(() async {
          for (final image in images) {
            await precacheImage(
              image.image,
              tester.element(find.byType(Image).first),
            );
          }
        });
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
      final boundary =
          boundaryKey.currentContext!.findRenderObject()!
              as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await boundary.toImage();
        try {
          final data = (await image.toByteData(
            format: ui.ImageByteFormat.png,
          ))!;
          final file = File('docs/screenshots/$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
          );
        } finally {
          image.dispose();
        }
      });
    }

    if (const bool.fromEnvironment('PLANNER_SCREENSHOTS')) {
      debugDisableShadows = false;
      try {
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light,
              home: WelcomeScreen(
                onStart: () {},
                onSignIn: () {},
                onRegister: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await capture('welcome');
        tester.view.physicalSize = const Size(1280, 800);
        await tester.pumpAndSettle();
        await capture('welcome-desktop');
        tester.view.physicalSize = const Size(390, 844);
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: ProviderScope(
              overrides: [
                taskRepositoryProvider.overrideWithValue(
                  InMemoryTaskRepository(demoTasks),
                ),
                projectRepositoryProvider.overrideWithValue(
                  InMemoryProjectRepository('demo'),
                ),
              ],
              child: TarteebApp(
                navigation: await readyNavigation(),
                initialLocation: '/personal',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await capture('planner');
        await tester.tap(find.byTooltip('Tasks'));
        await tester.pumpAndSettle();
        await capture('tasks');
        await tester.tap(find.byTooltip('Add'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add Project'));
        await tester.pumpAndSettle();
        await capture('add-project');
      } finally {
        debugDisableShadows = true;
      }
      await tester.pumpWidget(const SizedBox.shrink());
      return;
    }

    const all = bool.fromEnvironment('DESIGN_SCREENSHOTS');
    if (all || const bool.fromEnvironment('DASHBOARD_SCREENSHOTS')) {
      await mount(InMemoryTaskRepository(demoTasks));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Home'));
      await tester.pumpAndSettle();
      await capture('planner');
      tester.view.physicalSize = const Size(1280, 800);
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light,
            home: WelcomeScreen(
              accountsEnabled: true,
              onStart: () {},
              onRegister: () {},
              onSignIn: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await capture('welcome-desktop');
      if (!all) return;
    }

    if (all || const bool.fromEnvironment('BRANDING_SCREENSHOTS')) {
      tester.view.physicalSize = const Size(390, 844);
      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: AppTheme.light,
              darkTheme: AppTheme.dark,
              themeMode: mode,
              home: WelcomeScreen(
                onStart: () {},
                onRegister: () {},
                onSignIn: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => precacheImage(
            const AssetImage('assets/branding/launcher.png'),
            tester.element(find.byType(WelcomeScreen)),
          ),
        );
        await tester.pumpAndSettle();
        await capture('brand-welcome-${mode.name}');
        await mount(InMemoryTaskRepository(demoTasks), themeMode: mode);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byType(Checkbox).first);
        await tester.tap(find.byType(Checkbox).first);
        await tester.pumpAndSettle();
        await capture('brand-completion-${mode.name}');
      }
      if (!all) return;
    }

    if (const bool.fromEnvironment('DIAGNOSTICS_SCREENSHOTS')) {
      await mount(InMemoryTaskRepository(demoTasks));
      await tester.pumpAndSettle();
      runtimeErrorVisible.value = true;
      await tester.pumpAndSettle();
      await capture('diagnostics-runtime-recovery');
      runtimeErrorVisible.value = false;
      await tester.pumpWidget(
        RepaintBoundary(
          key: boundaryKey,
          child: const ConfigurationErrorApp(configurationFailure: false),
        ),
      );
      await tester.pumpAndSettle();
      await capture('diagnostics-startup-recovery');
      if (!all) return;
    }

    if (all || const bool.fromEnvironment('TASK_SCREENSHOTS')) {
      for (final (name, size, path, theme) in [
        ('list', const Size(390, 1200), '/personal/tasks', ThemeMode.light),
        (
          'detail',
          const Size(390, 1000),
          '/personal/tasks/personal-3',
          ThemeMode.light,
        ),
        (
          'create',
          const Size(390, 1200),
          '/personal/tasks/new',
          ThemeMode.light,
        ),
        (
          'edit-wide',
          const Size(1280, 1100),
          '/personal/tasks/personal-3/edit',
          ThemeMode.light,
        ),
        (
          'edit-dark',
          const Size(390, 1200),
          '/personal/tasks/personal-3/edit',
          ThemeMode.dark,
        ),
      ]) {
        tester.view.physicalSize = size;
        final navigation = await readyNavigation();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: ProviderScope(
              key: ObjectKey(navigation),
              overrides: [
                taskRepositoryProvider.overrideWithValue(
                  InMemoryTaskRepository(demoTasks),
                ),
              ],
              child: TarteebApp(
                navigation: navigation,
                initialLocation: path,
                themeMode: theme,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await capture('task-$name');
      }
      if (!all) return;
    }

    if (all || const bool.fromEnvironment('PERSONAL_SCREENSHOTS')) {
      for (final (name, size, path, theme) in [
        (
          'dashboard-mobile',
          const Size(390, 844),
          '/personal',
          ThemeMode.light,
        ),
        ('dashboard-full', const Size(390, 2100), '/personal', ThemeMode.light),
        (
          'dashboard-desktop',
          const Size(1280, 1100),
          '/personal',
          ThemeMode.light,
        ),
        ('dashboard-dark', const Size(1280, 1100), '/personal', ThemeMode.dark),
        (
          'planner',
          const Size(390, 1200),
          '/personal/planner',
          ThemeMode.light,
        ),
        ('tasks', const Size(390, 1000), '/personal/tasks', ThemeMode.light),
      ]) {
        tester.view.physicalSize = size;
        final navigation = await readyNavigation();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: ProviderScope(
              key: ObjectKey(navigation),
              overrides: [
                taskRepositoryProvider.overrideWithValue(
                  InMemoryTaskRepository(demoTasks),
                ),
              ],
              child: TarteebApp(
                navigation: navigation,
                initialLocation: path,
                themeMode: theme,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await capture('personal-$name');
      }
      if (!all) return;
    }

    if (all || const bool.fromEnvironment('CAMPUS_SCREENSHOTS')) {
      for (final (name, size, path, theme) in [
        ('dashboard-mobile', const Size(390, 1800), '/campus', ThemeMode.light),
        (
          'dashboard-desktop',
          const Size(1280, 1100),
          '/campus',
          ThemeMode.light,
        ),
        ('dashboard-dark', const Size(390, 1800), '/campus', ThemeMode.dark),
        (
          'course',
          const Size(390, 1400),
          '/campus/courses/software',
          ThemeMode.light,
        ),
        ('empty', const Size(390, 844), '/campus/resources', ThemeMode.light),
        ('loading', const Size(390, 844), '/campus', ThemeMode.light),
      ]) {
        tester.view.physicalSize = size;
        final navigation = await readyNavigation();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: ProviderScope(
              key: ObjectKey(navigation),
              overrides: [
                if (name == 'loading')
                  campusSourceProvider.overrideWithValue(
                    () => Completer<CampusData>().future,
                  ),
              ],
              child: TarteebApp(
                navigation: navigation,
                initialLocation: path,
                themeMode: theme,
              ),
            ),
          ),
        );
        if (name == 'loading') {
          await tester.pump(const Duration(milliseconds: 200));
        } else {
          await tester.pumpAndSettle();
        }
        await capture('campus-$name');
      }
      if (!all) return;
    }

    if (all || const bool.fromEnvironment('ONBOARDING_SCREENSHOTS')) {
      // A taller viewport documents the scrollable content, not a device capture.
      tester.view.physicalSize = const Size(390, 1040);
      for (final (name, path) in [
        ('welcome', AppRoutes.onboardingPath),
        ('privacy', AppRoutes.privacyPath),
        ('mode-selection', AppRoutes.chooseModePath),
        ('campus-preview', AppRoutes.campusPreviewPath),
        ('personal-preview', AppRoutes.personalPreviewPath),
        ('sign-in', AppRoutes.signInPath),
        ('registration', AppRoutes.registerPath),
      ]) {
        final navigation = testNavigation(
          auth: TestAuthSession(authenticated: false),
          store: MemoryNavigationStore(),
        );
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: ProviderScope(
              key: ObjectKey(navigation),
              child: TarteebApp(
                navigation: navigation,
                demoAccessEnabled: true,
                initialLocation: path,
                themeMode: ThemeMode.light,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await capture('onboarding-$name');
      }
      return;
    }

    if (const bool.fromEnvironment('THEME_SCREENSHOTS')) {
      await mount(
        InMemoryTaskRepository(demoTasks),
        themeMode: ThemeMode.light,
      );
      await tester.pumpAndSettle();
      await capture('theme-campus-light');
      await mount(InMemoryTaskRepository(demoTasks), themeMode: ThemeMode.dark);
      await tester.pumpAndSettle();
      await capture('theme-campus-dark');
      await tester.tap(find.text('Personal'));
      await tester.pumpAndSettle();
      await capture('theme-personal-dark');

      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await mount(
        InMemoryTaskRepository(demoTasks),
        themeMode: ThemeMode.light,
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('demo-1')),
        100,
      );
      await tester.pumpAndSettle();
      await capture('theme-large-text');
      return;
    }

    await mount(InMemoryTaskRepository(demoTasks));
    await tester.pumpAndSettle();
    await capture('campus');
    await tester.tap(find.text('Personal'));
    await tester.pumpAndSettle();
    await capture('personal-empty');

    final pending = _PendingRepository();
    await mount(pending);
    await tester.pump(const Duration(milliseconds: 200));
    await capture('loading');
    pending.result.completeError(
      StateError('Synthetic failure for UI evidence'),
    );
    await tester.pumpAndSettle();
    await capture('error');

    await tester.pumpWidget(
      RepaintBoundary(
        key: boundaryKey,
        child: createApp(
          const AppConfig(AppEnvironment.production),
          navigation: await readyNavigation(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await capture('production-preview');

    await tester.pumpWidget(
      RepaintBoundary(key: boundaryKey, child: const ConfigurationErrorApp()),
    );
    await tester.pumpAndSettle();
    await capture('configuration-error');
  });
}
