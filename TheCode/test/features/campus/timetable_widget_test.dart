import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/routing/navigation_controller.dart';
import 'package:tarteeb/app/routing/navigation_store.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/campus/application/timetable_providers.dart';
import 'package:tarteeb/features/campus/presentation/timetable_screen.dart';
import 'package:tarteeb/features/campus/presentation/schedule_warnings.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/dashboard/data/planning_dashboard_repository.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/application/planning_revision.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/settings/application/account_settings_view_model.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/presentation/task_editor_screen.dart';

import '../../support/account_settings_repository.dart';
import '../../app/task_validation_test.dart' show field;
import '../../app/task_flow_test.dart' show viewport, action;
import '../../support/navigation.dart';
import '../../support/planning_store.dart';
import '../../support/timetable.dart';

void main() {
  late ControlledPlanningStore store;
  setUp(() {
    store = ControlledPlanningStore();
    store.records
      ..clear()
      ..addAll(timetableFixture('alice'));
  });

  Future<GoRouter> mount(
    WidgetTester tester, {
    String path = '/campus/classes',
    bool pending = false,
    NavigationController? navigation,
  }) async {
    final repositories = firestorePlanningRepositories(store);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          liveDashboardEnabledProvider.overrideWithValue(true),
          planningRepositoriesProvider.overrideWithValue(repositories),
          dashboardRepositoryProvider.overrideWithValue(
            PlanningDashboardRepository(repositories),
          ),
          taskRepositoryProvider.overrideWithValue(InMemoryTaskRepository([])),
          taskScheduleCheckProvider.overrideWithValue(confirmCampusTask),
          appClockProvider.overrideWithValue(() => timetableNow),
        ],
        child: TarteebApp(
          navigation: navigation ?? await readyNavigation(),
          initialLocation: path,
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
    'Campus task editor checks a timed block while Personal stays independent',
    (tester) async {
      viewport(tester, const Size(900, 1800));
      store.records.add(
        CalendarDocument(
          metadata: DocumentMetadata(id: 'review', ownerId: 'alice'),
          mode: TaskMode.campus,
          title: 'Campus review',
          timeZone: 'UTC',
          startsAt: DateTime(2026, 12, 3, 9).toUtc(),
          endsAt: DateTime(2026, 12, 3, 10).toUtc(),
        ),
      );
      final router = await mount(tester, path: '/campus/tasks/new');
      Future<void> submit() async {
        await tester.enterText(field('Task title'), 'Practice');
        await tester.enterText(field('Start date'), '2026-12-03');
        await tester.enterText(field('End date'), '2026-12-03');
        await tester.enterText(field('Start time'), '09:15');
        await tester.enterText(field('End time'), '10:15');
        final create = action('Create task');
        await tester.ensureVisible(create);
        await tester.pumpAndSettle();
        await tester.tap(create);
        // The disabled task button animates while awaiting the warning.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      await submit();
      expect(find.text('Campus review'), findsOneWidget);
      await tester.tap(find.text('Keep both'));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/campus/tasks');
      router.go('/personal/tasks/new');
      await tester.pumpAndSettle();
      await submit();
      await tester.pumpAndSettle();
      expect(find.text('Schedule conflict'), findsNothing);
      expect(router.routeInformationProvider.value.uri.path, '/personal/tasks');
    },
  );
  testWidgets(
    'the selected week shows only its own saved conflicts and refresh clears resolved overlaps',
    (tester) async {
      final plan = CalendarDocument.studySession(
        metadata: DocumentMetadata(id: 'review', ownerId: 'alice'),
        course: store.records.whereType<CourseDocument>().last,
        startsAt: DateTime.utc(2026, 12, 7, 7, 30),
        timeZone: 'UTC',
        durationMinutes: 45,
      );
      store.records.add(plan);
      await mount(tester);
      expect(find.text('No schedule conflicts this week.'), findsOneWidget);
      await tapVisible(tester, find.byTooltip('Next week'));
      expect(find.text('1 schedule conflict'), findsOneWidget);
      expect(
        find.text('2026-12-07 09:30–10:00 · Africa/Cairo'),
        findsOneWidget,
      );
      expect(find.text('CS402 · State management · Fall'), findsOneWidget);
      expect(find.text('CS305 · Study session · Fall'), findsOneWidget);
      store.records.remove(plan);
      await tapVisible(tester, find.byTooltip('Refresh timetable'));
      expect(find.text('No schedule conflicts this week.'), findsOneWidget);
      expect(store.writes, 0);
    },
  );

  testWidgets(
    'dashboard opens a sorted current week, links the right course and keeps the week across modes',
    (tester) async {
      final router = await mount(tester, path: '/campus');
      await tapVisible(tester, find.text('Weekly timetable'));
      expect(find.text('Nov 30 – Dec 6, 2026'), findsOneWidget);
      expect(find.text('Africa/Cairo'), findsOneWidget);
      expect(find.text('Lecture · A101 · Fall'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('09:00–10:00')).dy,
        lessThan(tester.getTopLeft(find.text('14:00–15:00')).dy),
      );
      final reads = store.reads[TaskMode.campus];
      await tapVisible(tester, find.byTooltip('Next week'));
      expect(store.reads[TaskMode.campus], reads);
      expect(
        router.routeInformationProvider.value.uri.toString(),
        '/campus/classes?week=2026-12-07',
      );
      await tapVisible(tester, find.text('State management'));
      expect(find.text('Weekly meetings'), findsOneWidget);
      expect(find.text('CS402 · App Development'), findsOneWidget);
      await tapVisible(tester, find.text('Weekly timetable'));
      expect(find.text('Monday · Dec 7'), findsOneWidget);
      await tapVisible(tester, find.text('Personal'));
      expect(find.byType(TimetableScreen), findsNothing);
      expect(find.text('Weekly timetable'), findsNothing);
      await tapVisible(tester, find.text('Campus'));
      expect(find.text('Monday · Dec 7'), findsOneWidget);
      await tapVisible(tester, find.byTooltip('Next week'));
      expect(find.text('No classes this week'), findsOneWidget);
      await tapVisible(tester, find.byTooltip('Previous week'));
      expect(find.text('Monday · Dec 7'), findsOneWidget);
      await tapVisible(tester, find.text('This week'));
      expect(find.text('Monday · Nov 30'), findsOneWidget);
      expect(store.writes, 0);
    },
  );

  testWidgets(
    'switching modes while records load preserves the selected week',
    (tester) async {
      tester.view.physicalSize = const Size(384, 683);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final settings = MemoryAccountSettingsRepository()
        ..owner = 'alice'
        ..profiles['alice'] = {'timeZone': 'Africa/Cairo'};
      final preferences = AccountSettingsViewModel(settings);
      final navigation = NavigationController(
        auth: TestAuthSession(),
        store: MemoryNavigationStore(const NavigationSnapshot(onboarded: true)),
        preferences: preferences,
      );
      addTearDown(() async {
        navigation.dispose();
        navigation.auth.dispose();
        preferences.dispose();
        await settings.sessions.close();
      });
      await navigation.initialize();
      await mount(
        tester,
        path: '/campus/classes?week=2026-12-07',
        navigation: navigation,
      );
      await tester.ensureVisible(find.byTooltip('Next week'));
      await tester.pumpAndSettle();
      Future<void> switchMode(String label) async {
        store.readGate = Completer<void>();
        settings.writeGate = Completer<void>();
        await tester.tap(find.text(label));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        settings.writeGate!.complete();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        store.readGate!.complete();
        await tester.pumpAndSettle();
      }

      await switchMode('Personal');
      expect(find.byType(TimetableScreen), findsNothing);
      await switchMode('Campus');
      expect(find.text('Monday · Dec 7'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'date picker keeps a cancelled week and moves to the chosen Monday',
    (tester) async {
      final router = await mount(
        tester,
        path: '/campus/classes?week=2026-12-07',
      );
      await tapVisible(tester, find.byTooltip('Go to date'));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Monday · Dec 7'), findsOneWidget);
      await tapVisible(tester, find.byTooltip('Go to date'));
      await tester.tap(find.text('2'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text('Monday · Nov 30'), findsOneWidget);
      expect(
        router.routeInformationProvider.value.uri.toString(),
        '/campus/classes?week=2026-11-30',
      );
    },
  );

  testWidgets('pending, failure, retry and refresh keep the selected week', (
    tester,
  ) async {
    store.readGate = Completer<void>();
    await mount(tester, path: '/campus/classes?week=2026-12-07', pending: true);
    expect(find.text('Loading timetable'), findsOneWidget);
    store.readError = const RepositoryFailure(FailureKind.network);
    store.readGate!.complete();
    await tester.pumpAndSettle();
    expect(find.textContaining('Cannot reach the service'), findsOneWidget);
    expect(find.text('No classes this week'), findsNothing);
    store.readError = null;
    await tapVisible(tester, find.text('Retry'));
    expect(find.text('Monday · Dec 7'), findsOneWidget);
    store.records.removeWhere((r) => r is MeetingDocument);
    await tapVisible(tester, find.byTooltip('Refresh timetable'));
    expect(find.text('No classes this week'), findsOneWidget);
    expect(find.text('Dec 7 – Dec 13, 2026'), findsOneWidget);
  });

  test('only Campus revisions reload the snapshot and a late read cannot replace another owner', () async {
    store.readGate = Completer<void>();
    final other = ControlledPlanningStore('bob')
      ..records.removeWhere((r) => r is MeetingDocument);
    final container = ProviderContainer(
      overrides: [
        liveDashboardEnabledProvider.overrideWithValue(true),
        planningRepositoriesProvider.overrideWithValue(
          firestorePlanningRepositories(store),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(timetableRecordsProvider, (_, _) {});
    expect(store.reads, {TaskMode.campus: 4});
    container.updateOverrides([
      liveDashboardEnabledProvider.overrideWithValue(true),
      planningRepositoriesProvider.overrideWithValue(
        firestorePlanningRepositories(other),
      ),
    ]);
    expect(
      (await container.read(timetableRecordsProvider.future)).ownerId,
      'bob',
    );
    store.readGate!.complete();
    await container.pump();
    expect(
      container.read(timetableRecordsProvider).requireValue.meetings,
      isEmpty,
    );
    container
        .read(planningRevisionProvider(TaskMode.personal).notifier)
        .changed();
    await container.pump();
    expect(other.reads, {TaskMode.campus: 4});
    container
        .read(planningRevisionProvider(TaskMode.campus).notifier)
        .changed();
    await container.read(timetableRecordsProvider.future);
    expect(other.reads, {TaskMode.campus: 8});
  });

  testWidgets(
    'narrow screen and large type keep timetable and course details scrollable',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await mount(tester);
      await tester.scrollUntilVisible(
        find.text('Project clinic'),
        360,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Sunday · Dec 6'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
