import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/campus/presentation/upcoming_exams_screen.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/dashboard/data/planning_dashboard_repository.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/navigation.dart';
import '../../support/planning_store.dart';
import '../../support/upcoming_exams.dart';

void main() {
  late DateTime now;
  late ControlledPlanningStore store;
  setUp(() {
    now = examNow;
    store = ControlledPlanningStore();
    store.records
      ..clear()
      ..addAll(examFixture('alice'));
  });

  Future<GoRouter> mount(
    WidgetTester tester, {
    String path = '/campus/exams',
    bool pending = false,
    bool live = true,
    bool use24h = false,
  }) async {
    final repositories = firestorePlanningRepositories(store);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          liveDashboardEnabledProvider.overrideWithValue(live),
          planningRepositoriesProvider.overrideWithValue(repositories),
          dashboardRepositoryProvider.overrideWithValue(
            PlanningDashboardRepository(repositories),
          ),
          taskRepositoryProvider.overrideWithValue(InMemoryTaskRepository([])),
          appClockProvider.overrideWithValue(() => now),
        ],
        child: MediaQuery(
          data: MediaQueryData.fromView(tester.view)
              .copyWith(alwaysUse24HourFormat: use24h),
          child: TarteebApp(
            navigation: await readyNavigation(),
            initialLocation: path,
          ),
        ),
      ),
    );
    if (pending) {
      await tester.pump();
    } else {
      await tester.pumpAndSettle();
    }
    return GoRouter.of(tester.element(find.byType(Scaffold).first));
  }

  testWidgets(
    'Arabic exam times follow the locale and translate countdown units',
    (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('ar')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await mount(tester);
      final context = tester.element(find.byType(UpcomingExamsScreen));
      final material = MaterialLocalizations.of(context);
      final time = material.formatTimeOfDay(
        const TimeOfDay(hour: 13, minute: 15),
      );
      expect(find.textContaining(' · $time'), findsWidgets);
      expect(
        find.text(
          'يبدأ خلال ${material.formatDecimal(1)} س ${material.formatDecimal(15)} د',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'opens from Campus, keeps the correct same-code course, survives switching modes',
    (tester) async {
      final router = await mount(tester, path: '/campus', use24h: true);
      await tapVisible(tester, find.text('Upcoming exams'));
      expect(router.routeInformationProvider.value.uri.path, '/campus/exams');
      expect(find.text('Times shown in Africa/Cairo'), findsOneWidget);
      expect(find.text('Wednesday, December 2, 2026 · 13:15'), findsOneWidget);
      expect(find.text('Starts in 1 hr 15 min'), findsOneWidget);
      expect(find.text('90 min · Hall C'), findsNothing);
      expect(
        tester.getTopLeft(find.text('90 min · Hall A')).dy,
        lessThan(tester.getTopLeft(find.text('90 min · Hall B')).dy),
      );
      await tapVisible(tester, find.text('90 min · Hall B'));
      expect(find.text('CS402 · Systems Design'), findsOneWidget);
      expect(find.text('90 min · Hall A'), findsNothing);
      await tapVisible(tester, find.text('Upcoming exams'));
      expect(find.text('Starts in 10 days 2 hr'), findsOneWidget);
      await tapVisible(tester, find.text('Personal'));
      expect(find.byType(UpcomingExamsScreen), findsNothing);
      expect(find.text('Upcoming exams'), findsNothing);
      await tapVisible(tester, find.text('Campus'));
      expect(find.text('Starts in 1 hr 15 min'), findsOneWidget);
      expect(store.writes, 0);
    },
  );

  testWidgets(
    'clock ticks count down, show in-progress and remove ended exams without reads',
    (tester) async {
      now = examNow.add(const Duration(minutes: 74, seconds: 58));
      await mount(tester);
      final reads = store.reads[TaskMode.campus];
      expect(find.text('Starts in 2 sec'), findsOneWidget);
      Future<void> advance(Duration duration) async {
        now = now.add(duration);
        await tester.pump(duration);
        await tester.pumpAndSettle();
      }

      await advance(const Duration(seconds: 1));
      expect(find.text('Starts in 1 sec'), findsOneWidget);
      await advance(const Duration(seconds: 1));
      expect(find.text('In progress · 1 hr 30 min left'), findsOneWidget);
      await advance(const Duration(minutes: 90));
      expect(find.text('90 min · Hall A'), findsNothing);
      expect(find.text('90 min · Hall B'), findsOneWidget);
      await advance(const Duration(days: 11));
      expect(find.text('No upcoming exams'), findsOneWidget);
      expect(store.reads[TaskMode.campus], reads);
      expect(store.writes, 0);
    },
  );

  testWidgets(
    'pending, retry, refresh and account replacement keep exams isolated',
    (tester) async {
      store.readGate = Completer<void>();
      await mount(tester, pending: true);
      expect(find.text('Loading exams'), findsOneWidget);
      store.readError = const RepositoryFailure(FailureKind.network);
      store.readGate!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Cannot reach the service'), findsOneWidget);
      expect(find.text('No upcoming exams'), findsNothing);
      store.readError = null;
      await tapVisible(tester, find.text('Retry'));
      expect(find.text('90 min · Hall A'), findsOneWidget);
      store.records.removeWhere((r) => r.metadata.id == 'next');
      await tapVisible(tester, find.byTooltip('Refresh exams'));
      expect(find.text('90 min · Hall A'), findsNothing);
      expect(find.text('90 min · Hall B'), findsOneWidget);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(UpcomingExamsScreen)),
        listen: false,
      );
      final other = ControlledPlanningStore('bob');
      final repositories = firestorePlanningRepositories(other);
      container.updateOverrides([
        liveDashboardEnabledProvider.overrideWithValue(true),
        planningRepositoriesProvider.overrideWithValue(repositories),
        dashboardRepositoryProvider.overrideWithValue(
          PlanningDashboardRepository(repositories),
        ),
        taskRepositoryProvider.overrideWithValue(InMemoryTaskRepository([])),
        appClockProvider.overrideWithValue(() => now),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('No upcoming exams'), findsOneWidget);
      expect(find.text('90 min · Hall B'), findsNothing);
    },
  );

  testWidgets(
    'offline sample has a labeled fixed clock and no Firestore reads',
    (tester) async {
      await mount(tester, live: false);
      expect(find.textContaining('Sample as of'), findsOneWidget);
      expect(find.text('Starts in 2 hr'), findsOneWidget);
      expect(store.reads, isEmpty);
    },
  );

  testWidgets('large text and a narrow screen keep cards accessible', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await mount(tester);
    await tester.scrollUntilVisible(
      find.text('90 min · Hall B'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(tester.takeException(), isNull);
  });
}
