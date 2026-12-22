import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/campus/presentation/course_detail_screen.dart';
import 'package:tarteeb/features/campus/application/study_focus.dart';
import 'package:tarteeb/features/campus/presentation/study_focus_screen.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/focus/application/focus_session_records.dart';
import 'package:tarteeb/features/shared/focus/application/focus_timer_view_model.dart';
import 'package:tarteeb/features/shared/focus/presentation/focus_screen.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/settings/application/settings_providers.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';

import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';

import '../../support/course_details.dart';
import '../../support/focus.dart';
import '../../support/navigation.dart';
import '../../support/planning_store.dart';

void main() {
  late ControlledPlanningStore store;
  setUp(() {
    store = ControlledPlanningStore();
  });

  late DateTime now;
  late FocusTimerViewModel model;
  Future<void> mount(WidgetTester tester) async {
    now = courseNow;
    final repos = firestorePlanningRepositories(store);
    late ProviderContainer container;
    model = FocusTimerViewModel(
      MemoryFocusTimers(),
      clock: () => now,
      linkStudy: (owner, id) => resolveStudyFocus(repos, owner, id),
      saveSession: (timer) =>
          container.read(focusSessionRecorderProvider).save(timer),
    );
    container = ProviderContainer(
      overrides: [
        planningRepositoriesProvider.overrideWithValue(repos),
        appClockProvider.overrideWithValue(() => now),
        appNowProvider.overrideWith((ref) => Stream.value(now)),
        liveDashboardEnabledProvider.overrideWithValue(true),
        focusTimerViewModelProvider.overrideWithValue(model),
        focusSettingsProvider.overrideWith(
          (ref) async => FocusSettings.defaults,
        ),
      ],
    );
    addTearDown(model.dispose);
    addTearDown(container.dispose);
    await model.configure(store.ownerId);
    Widget page(Widget sliver) =>
        Scaffold(body: CustomScrollView(slivers: [sliver]));
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) =>
              page(const CourseDetailScreen(courseId: 'course-1')),
        ),
        GoRoute(
          path: '/campus/focus',
          builder: (_, state) =>
              page(StudyFocusScreen(id: state.uri.queryParameters['study']!)),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) =>
      tapVisible(tester, find.text(text).last);
  Future<void> enter(WidgetTester tester, String field, String value) async {
    final finder = find.byKey(ValueKey('study-$field'));
    await tester.ensureVisible(finder);
    await tester.enterText(finder, value);
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester) async {
    await tap(tester, 'Schedule study session');
    await enter(tester, 'date', '2027-01-12');
    await enter(tester, 'time', '09:15');
    await enter(tester, 'duration', '35');
  }

  testWidgets(
    'schedule, open the saved duration, finish and see actual time on return',
    (tester) async {
      await mount(tester);
      await fill(tester);
      await tap(tester, 'Save study session');
      expect(find.text('2027-01-12 09:15 · Africa/Cairo'), findsOneWidget);
      expect(find.text('35 min planned · 0 min 0 sec focused'), findsOneWidget);
      await tap(tester, 'Open focus timer');
      expect(find.text('35:00'), findsOneWidget);
      expect(find.text('Study session · 35 min'), findsOneWidget);
      await tap(tester, 'Start focus');
      now = now.add(const Duration(seconds: 65));
      await tap(tester, 'Finish');
      expect(find.text('1m 5s focused'), findsOneWidget);
      final saved = store.records.whereType<FocusDocument>().singleWhere(
        (f) => f.studySessionId != null,
      );
      expect(saved.studySessionId, 'new-record');
      expect(saved.courseId, 'course-1');
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
      await tester.pumpAndSettle();
      await tap(tester, 'Back to courses');
      expect(find.text('35 min planned · 1 min 5 sec focused'), findsOneWidget);
      await tap(tester, 'Refresh');
      expect(find.text('35 min planned · 1 min 5 sec focused'), findsOneWidget);
    },
  );

  testWidgets(
    'duration errors and write retries keep the draft on a small screen',
    (tester) async {
      tester.view.physicalSize = const Size(340, 620);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await mount(tester);
      await fill(tester);
      await enter(tester, 'duration', '181');
      await tap(tester, 'Save study session');
      expect(find.text('Enter 1 to 180 whole minutes.'), findsOneWidget);
      expect(store.writes, 0);
      await enter(tester, 'duration', '30');
      store.writeError = const RepositoryFailure(FailureKind.forbidden);
      await tap(tester, 'Save study session');
      expect(find.text('09:15'), findsOneWidget);
      expect(store.writes, 1);
      store.writeError = null;
      await tap(tester, 'Save study session');
      expect(find.text('30 min planned · 0 min 0 sec focused'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Personal hides the active study link and cannot replace the timer',
    (tester) async {
      await mount(tester);
      await fill(tester);
      await tap(tester, 'Save study session');
      await tap(tester, 'Open focus timer');
      await tap(tester, 'Start focus');
      final receipt = model.state.timer!.sessionId;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            focusTimerViewModelProvider.overrideWithValue(model),
            focusSettingsProvider.overrideWith(
              (ref) async => FocusSettings.defaults,
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: CustomScrollView(
                slivers: [FocusScreen(mode: TaskMode.personal)],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Open Campus focus'), findsOneWidget);
      expect(find.textContaining('SWAPD402'), findsNothing);
      expect(find.text('Start focus'), findsNothing);
      expect(model.state.timer!.sessionId, receipt);
    },
  );

  testWidgets('Start rechecks the plan and refresh handles a removed session', (
    tester,
  ) async {
    await mount(tester);
    await fill(tester);
    await tap(tester, 'Save study session');
    await tap(tester, 'Open focus timer');
    store.records.removeWhere((r) => r.metadata.id == 'new-record');
    await tap(tester, 'Start focus');
    expect(model.state.timer, isNull);
    expect(find.textContaining('Refresh the linked record'), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 600));
    await tester.pumpAndSettle();
    await tap(tester, 'Refresh study session');
    expect(find.text('Study session unavailable'), findsOneWidget);
    expect(find.text('Start focus'), findsNothing);
  });
}
