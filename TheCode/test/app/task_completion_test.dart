import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard_repository.dart';
import 'package:tarteeb/features/shared/tasks/presentation/task_completion_control.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../support/navigation.dart';
import '../features/shared/tasks/task_completion_test.dart'
    show PendingStatusTasks, sample;
import 'task_flow_test.dart' as flow;

class TaskDashboard implements DashboardRepository {
  TaskDashboard(this.tasks);
  final InMemoryTaskRepository tasks;
  @override
  String get ownerId => 'alice';
  @override
  Future<DashboardRecords> read(TaskMode mode) async => DashboardRecords(
    ownerId: ownerId,
    timeZone: 'UTC',
    tasks: [
      for (final task in await tasks.fetchTasks(mode))
        TaskDocument(
          metadata: DocumentMetadata(id: task.id, ownerId: ownerId),
          mode: task.mode,
          title: task.title,
          status: task.status,
          dueDate: task.dueDate,
          dueAt: task.dueAt,
        ),
    ],
  );
}

Future<void> mount(
  WidgetTester tester,
  InMemoryTaskRepository tasks,
  String path, {
  DateTime Function()? clock,
  bool persistent = false,
}) async {
  final navigation = testNavigation(auth: TestAuthSession(authenticated: true));
  await navigation.initialize();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        taskRepositoryProvider.overrideWithValue(tasks),
        liveDashboardEnabledProvider.overrideWithValue(true),
        dashboardRepositoryProvider.overrideWithValue(TaskDashboard(tasks)),
        appClockProvider.overrideWithValue(
          clock ?? () => DateTime.utc(2026, 12, 2, 12),
        ),
        if (persistent) persistentTasksEnabledProvider.overrideWithValue(true),
        if (persistent)
          profileProvider.overrideWith(
            (ref) async => UserDocument(
              metadata: DocumentMetadata(id: 'alice', ownerId: 'alice'),
              displayName: 'Alice',
              timeZone: 'Africa/Cairo',
            ),
          ),
      ],
      child: TarteebApp(
        navigation: navigation,
        initialLocation: path,
        demoAccessEnabled: true,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder checkbox(String id) => find.descendant(
  of: find.byWidgetPredicate(
    (w) => w is TaskCompletionControl && w.task.id == id,
  ),
  matching: find.byType(Checkbox),
);
void main() {
  for (final mode in TaskMode.values) {
    testWidgets(
      '${mode.name}: list completion and detail reopening update the correct record',
      (tester) async {
        flow.viewport(tester, const Size(900, 1500));
        final other = mode == TaskMode.campus
            ? TaskMode.personal
            : TaskMode.campus;
        final tasks = InMemoryTaskRepository([
          Task(
            id: 'opaque',
            title: 'Overdue work',
            mode: mode,
            status: TaskStatus.inProgress,
            dueDate: '2026-12-01',
          ),
          Task(id: 'other', title: 'Other mode', mode: other),
        ]);
        await mount(tester, tasks, '/${mode.name}/tasks');
        await tapVisible(tester, find.text('All dates'));
        expect(find.text('Overdue'), findsOneWidget);
        await tapVisible(tester, checkbox('opaque'));
        expect(
          flow.router(tester).routeInformationProvider.value.uri.path,
          '/${mode.name}/tasks',
        );
        expect(find.text('Overdue'), findsNothing);
        expect(tester.widget<Checkbox>(checkbox('opaque')).value, isTrue);
        expect(tester.widget<Checkbox>(checkbox('other')).value, isFalse);
        expect((await tasks.fetchTasks(mode)).single.isCompleted, isTrue);
        expect((await tasks.fetchTasks(other)).single.isCompleted, isFalse);
        flow.router(tester).go('/${mode.name}/tasks/opaque');
        await tester.pumpAndSettle();
        await tapVisible(tester, flow.action('Reopen task'));
        expect(find.text('Task reopened.'), findsOneWidget);
        expect(find.text('Overdue'), findsOneWidget);
        final reopened = (await tasks.fetchTasks(mode)).single;
        expect(
          (reopened.status, reopened.dueDate),
          (TaskStatus.toDo, '2026-12-01'),
        );
        flow.router(tester).go('/${other.name}/tasks');
        await tester.pumpAndSettle();
        await tapVisible(tester, find.text('All dates'));
        expect(tester.widget<Checkbox>(checkbox('opaque')).value, isFalse);
        expect(find.text('Overdue'), findsOneWidget);
        expect(tester.widget<Checkbox>(checkbox('other')).value, isFalse);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'pending/failure keeps checkbox and counts; explicit retry completes',
    (tester) async {
      flow.viewport(tester, const Size(900, 1500));
      final tasks = PendingStatusTasks()..gate = Completer<void>();
      await mount(tester, tasks, '/campus/tasks');
      await tapVisible(tester, find.text('All dates'));
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      expect(find.text('Updating status'), findsOneWidget);
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).onChanged, isNull);
      expect(tasks.writes, 1);
      tasks.failure = StateError('Private backend details');
      tasks.gate!.complete();
      await tester.pumpAndSettle();
      expect(
        find.text('Status could not be updated. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Private backend details'), findsNothing);
      expect(find.text('Overdue'), findsOneWidget);
      tasks.failure = null;
      await tapVisible(tester, find.byType(Checkbox));
      expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
      expect(find.text('Overdue'), findsNothing);
      expect(
        (await tasks.fetchTasks(TaskMode.campus)).single.isCompleted,
        isTrue,
      );
    },
  );

  testWidgets('account-local midnight derives overdue without a write', (
    tester,
  ) async {
    final tasks = PendingStatusTasks();
    var now = DateTime.utc(2026, 12, 1, 21, 59);
    await mount(
      tester,
      tasks,
      '/campus/tasks',
      clock: () => now,
      persistent: true,
    );
    await tapVisible(tester, find.text('All dates'));
    expect(find.text('Overdue'), findsNothing);
    now = DateTime.utc(2026, 12, 1, 22);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('Overdue'), findsOneWidget);
    expect(tasks.writes, 0);
    expect(
      (await tasks.fetchTasks(TaskMode.campus)).single.status,
      sample.status,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
