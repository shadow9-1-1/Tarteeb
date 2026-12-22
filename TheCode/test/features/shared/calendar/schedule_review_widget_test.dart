import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/campus/presentation/schedule_warnings.dart';
import 'package:tarteeb/features/shared/calendar/application/calendar_view_model.dart';
import 'package:tarteeb/features/shared/calendar/data/task_calendar_repository.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/presentation/task_schedule_check.dart';

import '../../../app/task_flow_test.dart' show viewport, action;
import '../../../app/task_validation_test.dart' show field;
import '../../../support/navigation.dart';

void main() {
  const campus = TaskMode.campus;
  final start = DateTime(2028, 2, 29, 9), end = DateTime(2028, 2, 29, 10);
  late InMemoryTaskRepository tasks;

  Future<void> mount(WidgetTester t, String path) async {
    viewport(t, const Size(900, 1800));
    tasks = InMemoryTaskRepository([
      Task(
        id: 'original',
        mode: campus,
        title: 'Lab',
        startsAt: start,
        endsAt: end,
      ),
      Task(
        id: 'done',
        mode: campus,
        title: 'Revision',
        startsAt: start,
        endsAt: end,
        isCompleted: true,
      ),
      Task(
        id: 'private',
        mode: TaskMode.personal,
        title: 'Personal appointment',
        startsAt: start,
        endsAt: end,
      ),
    ]);
    final nav = testNavigation(auth: TestAuthSession(authenticated: true));
    await nav.initialize();
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          taskRepositoryProvider.overrideWithValue(tasks),
          calendarRepositoryProvider.overrideWithValue(
            TaskCalendarRepository(tasks),
          ),
          taskScheduleCheckProvider.overrideWithValue(confirmDemoCampusTask),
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

  // The form remains busy while awaiting the user's decision.
  Future<void> submit(WidgetTester t, Finder button) async {
    await t.ensureVisible(button);
    await t.pumpAndSettle();
    await t.tap(button);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
  }

  testWidgets(
    'FR-I01 Campus demo names only open same-mode conflicts and rechecks Keep both',
    (t) async {
      await mount(t, '/campus/tasks/new');
      for (final input in {
        'Task title': 'Workshop',
        'Start date': '2028-02-29',
        'Start time': '09:30',
        'End date': '2028-02-29',
        'End time': '10:00',
      }.entries) {
        await t.enterText(field(input.key), input.value);
      }
      await submit(t, action('Create task'));
      expect(find.text('Lab'), findsOneWidget);
      expect(find.text('Revision'), findsNothing);
      expect(find.text('Personal appointment'), findsNothing);
      await tasks.createTask(
        mode: campus,
        title: 'New event',
        startsAt: start,
        endsAt: end,
      );
      await t.tap(find.text('Keep both'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.pump(const Duration(milliseconds: 500));
      expect(find.textContaining('Your schedule changed'), findsOneWidget);
      expect(find.text('New event'), findsOneWidget);
      expect(await tasks.fetchTasks(campus), hasLength(3));
      await t.tap(find.text('Keep all'));
      await t.pumpAndSettle();
      expect(
        (await tasks.fetchTasks(campus))
            .where((task) => task.title == 'Workshop'),
        hasLength(1),
      );
    },
  );

  testWidgets(
    'reopening a timed task needs approval, dismissing keeps it complete',
    (t) async {
      await mount(t, '/campus/tasks/done');
      Future<bool> complete() async =>
          (await tasks.fetchTasks(campus))
              .singleWhere((task) => task.id == 'done')
              .isCompleted;
      await submit(t, action('Reopen task'));
      expect(find.text('Lab'), findsOneWidget);
      await t.tapAt(const Offset(5, 5));
      await t.pumpAndSettle();
      expect(await complete(), isTrue);
      await submit(t, action('Reopen task'));
      await t.tap(find.text('Keep both'));
      await t.pumpAndSettle();
      expect(await complete(), isFalse);
    },
  );
}
