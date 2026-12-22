import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/features/personal/presentation/personal_planner_screen.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard_repository.dart';
import 'package:tarteeb/features/shared/dashboard/presentation/mode_dashboard_screen.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import 'dashboard_test.dart' as fixtures;

class DashboardStub implements DashboardRepository {
  @override
  String get ownerId => 'alice';
  DashboardRecords data = fixtures.records();
  Object? error;
  Completer<void>? gate;
  int reads = 0;
  @override
  Future<DashboardRecords> read(TaskMode mode) async {
    reads++;
    await gate?.future;
    if (error != null) throw error!;
    return data;
  }
}

void main() {
  testWidgets(
    'upcoming entry retains the offline demo without requiring Firebase',
    (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: CustomScrollView(
                slivers: [PersonalPlannerScreen(section: 'upcoming')],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your daily planner'), findsOneWidget);
      expect(find.byType(ModeDashboardScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  Future<GoRouter> mount(
    WidgetTester tester,
    DashboardStub repository, {
    TaskMode mode = TaskMode.campus,
    double scale = 1,
    bool dark = false,
  }) async {
    final router = GoRouter(
      initialLocation: '/${mode.name}',
      routes: [
        for (final m in TaskMode.values) ...[
          GoRoute(
            path: '/${m.name}',
            builder: (_, _) => Scaffold(
              body: CustomScrollView(slivers: [ModeDashboardScreen(mode: m)]),
            ),
          ),
          GoRoute(
            path: '/${m.name}/upcoming',
            builder: (_, _) => Scaffold(
              body: CustomScrollView(
                slivers: [ModeDashboardScreen(mode: m, section: 'upcoming')],
              ),
            ),
          ),
          GoRoute(
            path: '/${m.name}/tasks/:id',
            builder: (_, state) =>
                Scaffold(body: Text('Task ${state.pathParameters['id']}')),
          ),
        ],
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dashboardRepositoryProvider.overrideWithValue(repository),
          dashboardClockProvider.overrideWithValue(() => fixtures.now),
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
    'loading, network failure, explicit retry, empty result and resume refresh',
    (tester) async {
      final repository = DashboardStub()..gate = Completer<void>();
      await mount(tester, repository);
      expect(find.text('Loading your dashboard'), findsOneWidget);
      expect(find.byType(DashboardCountCard), findsNothing);
      repository.error = const RepositoryFailure(FailureKind.network);
      repository.gate!.complete();
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Cannot reach the service. Check your connection, then retry.',
        ),
        findsOneWidget,
      );
      expect(find.text('Nothing upcoming'), findsNothing);
      repository.error = null;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      // The activity section is lazy and may be below the Campus actions.
      await tester.scrollUntilVisible(find.text('Nothing upcoming'), 300);
      expect(find.text('Nothing upcoming'), findsOneWidget);
      expect(repository.reads, 2);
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
      expect(repository.reads, 3);
    },
  );
  testWidgets(
    'mode-specific totals, six-item preview, full list and opaque task link',
    (tester) async {
      final repository = DashboardStub()
        ..data = fixtures.records(
          tasks: [
            for (var i = 0; i < 8; i++)
              fixtures.task('AbC_$i', dueAt: fixtures.now),
            fixtures.task(
              'Personal',
              mode: TaskMode.personal,
              dueAt: fixtures.now,
            ),
          ],
        );
      final router = await mount(tester, repository);
      await tester.pumpAndSettle();
      expect(find.text('Find study time'), findsOneWidget);
      expect(
        tester
            .widgetList<DashboardCountCard>(find.byType(DashboardCountCard))
            .first
            .count,
        8,
      );
      expect(find.byType(DashboardActivityCard).evaluate().length, lessThan(6));
      await tester.scrollUntilVisible(find.text('AbC_5'), 300);
      expect(find.text('AbC_6'), findsNothing);
      await tester.scrollUntilVisible(find.text('View all 8 activities'), 300);
      await tester.pumpAndSettle();
      await tester.tap(find.text('View all 8 activities'));
      await tester.pumpAndSettle();
      expect(find.byType(DashboardActivityCard).evaluate().length, lessThan(8));
      await tester.scrollUntilVisible(find.text('AbC_7'), 300);
      await tester.pumpAndSettle();
      await tester.tap(find.text('AbC_7'));
      await tester.pumpAndSettle();
      expect(
        router.routeInformationProvider.value.uri.path,
        '/campus/tasks/AbC_7',
      );
      expect(
        AppRoutes.destination('/campus/tasks/AbC_7'),
        '/campus/tasks/AbC_7',
      );
      router.go('/personal');
      await tester.pumpAndSettle();
      expect(find.text('Your personal day'), findsOneWidget);
      expect(find.text('Find study time'), findsNothing);
      expect(find.text('Habits scheduled today'), findsOneWidget);
      expect(find.text('Active courses'), findsNothing);
      expect(
        tester
            .widgetList<DashboardCountCard>(find.byType(DashboardCountCard))
            .first
            .count,
        1,
      );
      await tester.scrollUntilVisible(find.text('Personal'), 300);
      expect(find.text('Personal'), findsOneWidget);
      expect(find.text('AbC_0'), findsNothing);
    },
  );
  for (final dark in [false, true]) {
    testWidgets('small viewport at 3x text scale, dark=$dark', (tester) async {
      tester.view.reset();
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final repository = DashboardStub()
        ..data = fixtures.records(
          tasks: [
            fixtures.task(
              'A very long task title with several words',
              dueAt: fixtures.now,
            ),
          ],
        );
      await mount(tester, repository, scale: 3, dark: dark);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.byType(DashboardActivityCard),
        400,
        maxScrolls: 40,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
