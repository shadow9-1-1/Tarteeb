import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/personal/application/habit_completion_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_habit_completion_repository.dart';
import 'package:tarteeb/features/personal/domain/habit_completion.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/summary/application/summary_view_model.dart';
import 'package:tarteeb/features/shared/summary/data/planning_summary_repository.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../app/summary_test.dart' show field, metric;
import '../../app/task_flow_test.dart' show router, viewport;
import '../../support/navigation.dart';
import '../../support/planning_store.dart';

class _Logs extends InMemoryHabitCompletionRepository {
  _Logs(super.habits);
  bool fail = false;
  int reads = 0;
  @override
  Future<List<HabitCompletion>> list(String habitId) async {
    reads++;
    if (fail) throw const RepositoryFailure(FailureKind.network);
    return super.list(habitId);
  }
}

void main() {
  final now = DateTime.utc(2026, 12, 17, 12);
  late ControlledPlanningStore store;
  late _Logs logs;
  late HabitDocument habit;
  DocumentMetadata meta(String id) =>
      DocumentMetadata(id: id, ownerId: 'alice');
  setUp(() async {
    store = ControlledPlanningStore();
    habit = HabitDocument(
      metadata: meta('walk'),
      title: 'Walk',
      weekdays: LocalRepeat.daily,
      startDate: '2026-12-16',
      timeZone: 'UTC',
    );
    store.records
      ..clear()
      ..addAll([
        UserDocument(
          metadata: meta('alice'),
          displayName: 'Alice',
          timeZone: 'UTC',
        ),
        habit,
        TaskDocument(
          metadata: meta('one'),
          mode: TaskMode.personal,
          title: 'Library',
          status: TaskStatus.completed,
          completedAt: now,
        ),
        FocusDocument(
          metadata: meta('f'),
          mode: TaskMode.personal,
          startedAt: now.subtract(const Duration(minutes: 10)),
          endedAt: now,
          durationSeconds: 305,
        ),
      ]);
    logs = _Logs(firestorePlanningRepositories(store).habits);
    await logs.setCompleted(habit, '2026-12-16', true, now: now);
  });
  Future<void> mount(WidgetTester t, String path) async {
    await t.pumpWidget(const SizedBox.shrink());
    await t.pumpAndSettle();
    final nav = testNavigation(auth: TestAuthSession(authenticated: true));
    await nav.initialize();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          appClockProvider.overrideWithValue(() => now),
          habitCompletionRepositoryProvider.overrideWithValue(logs),
          taskRepositoryProvider.overrideWithValue(
            InMemoryTaskRepository(const []),
          ),
          productivitySummaryRepositoryProvider.overrideWithValue(
            PlanningSummaryRepository(firestorePlanningRepositories(store)),
          ),
        ],
        child: TarteebApp(
          navigation: nav,
          initialLocation: path,
          demoAccessEnabled: true,
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  testWidgets(
    'FR-P14 dashboard, selected dates, refresh, reload and Campus isolation',
    (t) async {
      viewport(t, const Size(800, 1700));
      await mount(t, '/personal');
      expect(find.text('1 of 2'), findsOneWidget);
      await tapVisible(t, find.text('View summary'));
      expect(metric(t, 'Recorded focus time'), '0h 5m 5s');
      expect(metric(t, 'Completed tasks'), '1');
      expect(find.text('50% of scheduled habit days complete'), findsOneWidget);
      expect(find.text('1 of 2 days · 50%'), findsOneWidget);
      await t.enterText(field('From date'), '2026-12-17');
      await tapVisible(t, find.text('Show summary'));
      expect(find.text('0 of 1 check-ins'), findsOneWidget);
      final saved = router(t).routeInformationProvider.value.uri.toString();
      expect(saved, contains('from=2026-12-17'));
      await logs.setCompleted(habit, '2026-12-17', true, now: now);
      await tapVisible(t, find.text('Refresh summary'));
      expect(find.text('1 of 1 check-ins'), findsOneWidget);
      await mount(t, saved);
      expect(find.text('1 of 1 check-ins'), findsOneWidget);
      final reads = logs.reads;
      router(t).go('/campus/summary');
      await t.pumpAndSettle();
      expect(find.text('Habit performance'), findsNothing);
      expect(logs.reads, reads);
      expect(metric(t, 'Completed tasks'), '0');
    },
  );
  testWidgets('a failed habit read has a retry and never shows a false zero', (
    t,
  ) async {
    viewport(t, const Size(700, 1600));
    logs.fail = true;
    await mount(t, '/personal/summary');
    expect(find.text('Retry habit history'), findsOneWidget);
    expect(find.text('0 of 2 check-ins'), findsNothing);
    logs.fail = false;
    await tapVisible(t, find.text('Retry habit history'));
    expect(find.text('1 of 2 check-ins'), findsOneWidget);
    await t.enterText(field('Through date'), '2026-12-15');
    await tapVisible(t, find.text('Show summary'));
    expect(find.textContaining('No habit days scheduled'), findsOneWidget);
  });
  testWidgets(
    'habit-only history stays visible on narrow screens at large text',
    (t) async {
      viewport(t, const Size(340, 900), 2);
      store.records.removeWhere((d) => d is TaskDocument || d is FocusDocument);
      await mount(t, '/personal/summary');
      await t.scrollUntilVisible(
        find.text('1 of 2 check-ins'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      expect(find.text('1 of 2 check-ins'), findsOneWidget);
      expect(find.text('No activity in this range'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
