import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/personal/presentation/personal_screen.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/dashboard/presentation/mode_dashboard_screen.dart';
import 'package:tarteeb/features/shared/planning/application/planning_revision.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../shared/dashboard/dashboard_test.dart' as f;
import '../shared/dashboard/dashboard_widget_test.dart' show DashboardStub;

void main() {
  Future<GoRouter> mount(
    WidgetTester tester,
    DashboardStub repository, {
    DateTime Function()? clock,
    double scale = 1,
    bool dark = false,
  }) async {
    final router = GoRouter(
      initialLocation: '/personal',
      routes: [
        GoRoute(
          path: '/personal',
          builder: (_, _) => const Scaffold(
            body: CustomScrollView(slivers: [PersonalScreen()]),
          ),
        ),
        GoRoute(
          path: '/campus',
          builder: (_, _) => const Scaffold(
            body: CustomScrollView(
              slivers: [ModeDashboardScreen(mode: TaskMode.campus)],
            ),
          ),
        ),
        for (final path in [
          '/personal/tasks/new',
          '/personal/tasks',
          '/personal/calendar',
          '/personal/upcoming',
        ])
          GoRoute(
            path: path,
            builder: (_, _) => Scaffold(body: Text(path)),
          ),
        GoRoute(
          path: '/personal/tasks/:id',
          builder: (_, state) =>
              Scaffold(body: Text('Task ${state.pathParameters['id']}')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          liveDashboardEnabledProvider.overrideWithValue(true),
          dashboardRepositoryProvider.overrideWithValue(repository),
          dashboardClockProvider.overrideWithValue(clock ?? () => f.now),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pump();
    return router;
  }

  testWidgets(
    'loading, failure, explicit retry, empty sections and refresh failure',
    (tester) async {
      final repository = DashboardStub()..gate = Completer<void>();
      await mount(tester, repository);
      await tester.scrollUntilVisible(
        find.text('Loading your personal day'),
        250,
      );
      expect(find.text('Loading your personal day'), findsOneWidget);
      expect(find.byType(DashboardCountCard), findsNothing);
      repository.error = const RepositoryFailure(FailureKind.network);
      repository.gate!.complete();
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Retry'), 250);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('No personal events today.'), findsNothing);
      repository.error = null;
      await tester.ensureVisible(find.text('Retry'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('No personal events today.'),
        300,
      );
      expect(find.text('No personal events today.'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('No habit actions scheduled today.'),
        300,
      );
      expect(find.text('No habit actions scheduled today.'), findsOneWidget);
      expect(repository.reads, 2);
      repository.error = const RepositoryFailure(FailureKind.network);
      await tester.scrollUntilVisible(find.text('Refresh'), -400);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Refresh'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Retry'), 250);
      expect(find.byType(DashboardCountCard), findsNothing);
      expect(find.text('No personal events today.'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
    },
  );

  testWidgets('whole daily lists, task details, shortcuts and mode isolation', (
    tester,
  ) async {
    final repository = DashboardStub()
      ..data = f.records(
        tasks: [
          for (var i = 0; i < 8; i++)
            f.task('daily-$i', mode: TaskMode.personal, dueDate: '2026-12-01'),
          f.task(
            'done',
            mode: TaskMode.personal,
            dueDate: '2026-12-01',
            status: TaskStatus.completed,
          ),
          f.task('future', mode: TaskMode.personal, dueDate: '2026-12-02'),
          f.task('campus-only', dueAt: f.now),
        ],
        habits: [f.habit('Anytime habit')],
        calendar: [
          f.event(
            'Morning event',
            mode: TaskMode.personal,
            start: DateTime.utc(2026, 12, 1, 8),
            end: DateTime.utc(2026, 12, 1, 9),
          ),
        ],
      );
    final router = await mount(tester, repository);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('1 of 9 today’s tasks completed'),
      250,
    );
    expect(find.text('1 of 9 today’s tasks completed'), findsOneWidget);
    expect(find.text('daily-7'), findsNothing);
    await tester.scrollUntilVisible(find.text('daily-7'), 300);
    // Lay out the new viewport before looking for the adjacent lazy row.
    await tester.pumpAndSettle();
    expect(find.text('daily-7'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('done'), 300);
    expect(find.text('done'), findsOneWidget);
    expect(find.text('future'), findsNothing);
    expect(find.text('campus-only'), findsNothing);
    await tester.scrollUntilVisible(find.text('Morning event'), 300);
    expect(find.text('Morning event'), findsOneWidget);
    expect(find.text('Ended'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Anytime habit'), 300);
    expect(find.text('Anytime habit'), findsOneWidget);
    expect(find.text('Any time today · No reminder'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('daily-7'), -300);
    await tester.pumpAndSettle();
    await tester.tap(find.text('daily-7'));
    await tester.pumpAndSettle();
    expect(find.text('Task daily-7'), findsOneWidget);
    router.go('/personal');
    await tester.pumpAndSettle();
    for (final (label, path) in [
      ('Add task', '/personal/tasks/new'),
      ('Personal tasks', '/personal/tasks'),
      ('Calendar', '/personal/calendar'),
      ('Upcoming activity', '/personal/upcoming'),
    ]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, path);
      router.go('/personal');
      await tester.pumpAndSettle();
    }
    router.go('/campus');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('campus-only'), 300);
    expect(find.text('campus-only'), findsOneWidget);
    expect(find.text('Anytime habit'), findsNothing);
    expect(find.text('Morning event'), findsNothing);
  });

  testWidgets(
    'clock rollover recomputes without reads; revisions and resume reload',
    (tester) async {
      var now = DateTime.utc(2026, 12, 1, 23, 59);
      final repository = DashboardStub()
        ..data = f.records(
          tasks: [
            f.task('today', mode: TaskMode.personal, dueDate: '2026-12-01'),
            f.task('tomorrow', mode: TaskMode.personal, dueDate: '2026-12-02'),
          ],
        );
      await mount(tester, repository, clock: () => now);
      await tester.pumpAndSettle();
      expect(find.text('tomorrow'), findsNothing);
      final reads = repository.reads;
      now = DateTime.utc(2026, 12, 2);
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('tomorrow'), 300);
      await tester.pumpAndSettle();
      expect(find.text('tomorrow'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Earlier overdue tasks'), 300);
      expect(find.text('Earlier overdue tasks'), findsOneWidget);
      expect(repository.reads, reads);
      repository.data = f.records();
      ProviderScope.containerOf(tester.element(find.byType(PersonalScreen)))
          .read(planningRevisionProvider(TaskMode.personal).notifier)
          .changed();
      await tester.pumpAndSettle();
      expect(find.text('tomorrow'), findsNothing);
      expect(repository.reads, reads + 1);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      expect(repository.reads, reads + 2);
    },
  );

  for (final dark in [false, true]) {
    testWidgets('320px with 3x text scale, dark=$dark', (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repository = DashboardStub()
        ..data = f.records(
          tasks: [
            f.task(
              'A long personal task title with several words',
              mode: TaskMode.personal,
              dueDate: '2026-12-01',
            ),
          ],
          habits: [f.habit('A long personal habit action title')],
          calendar: [
            f.event('A long personal event title', mode: TaskMode.personal),
          ],
        );
      await mount(tester, repository, scale: 3, dark: dark);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('A long personal habit action title'),
        400,
        maxScrolls: 60,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
