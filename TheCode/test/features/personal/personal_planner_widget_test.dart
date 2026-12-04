import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/personal/presentation/personal_task_planner_screen.dart';
import 'package:tarteeb/features/personal/presentation/planner_schedule_dialog.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../app/task_flow_test.dart' as flow;
import '../../support/navigation.dart';

const task = Task(
  id: 'a',
  title: 'Plan groceries',
  mode: TaskMode.personal,
  dueDate: '2027-01-01',
);

class ControlledPlanTasks extends InMemoryTaskRepository {
  ControlledPlanTasks() : super([task]);
  Completer<void>? gate;
  Object? error;
  int writes = 0;
  @override
  Future<Task> setPersonalSchedule({
    required String id,
    required DateTime? start,
    required DateTime? end,
  }) async {
    writes++;
    await gate?.future;
    if (error != null) throw error!;
    return super.setPersonalSchedule(id: id, start: start, end: end);
  }
}

Finder field(String label) => find.widgetWithText(TextFormField, label);
Future<void> tap(WidgetTester tester, String label) =>
    tapVisible(tester, find.text(label).last);
Future<void> schedule(WidgetTester tester) async {
  await tap(tester, 'Schedule');
  await tester.enterText(field('Start date'), '2026-12-04');
  await tester.enterText(field('Start time'), '09:00');
  await tester.enterText(field('End date'), '2026-12-04');
  await tester.enterText(field('End time'), '10:00');
}

class RetryPlanReads extends InMemoryTaskRepository {
  RetryPlanReads() : super([]);
  final first = Completer<List<Task>>();
  int reads = 0;
  @override
  Future<List<Task>> fetchTasks(TaskMode mode) =>
      ++reads == 1 ? first.future : super.fetchTasks(mode);
}

void main() {
  testWidgets('loading and safe read error retry to empty', (tester) async {
    final repo = RetryPlanReads();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [taskRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(
          home: Scaffold(
            body: CustomScrollView(slivers: [PersonalTaskPlannerScreen()]),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Loading your plan'), findsOneWidget);
    repo.first.completeError(StateError('private backend details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('private backend'), findsNothing);
    await tap(tester, 'Retry planner');
    expect(find.text('No tasks scheduled'), findsOneWidget);
    expect(repo.reads, 2);
  });

  testWidgets(
    'unchanged DST fold keeps exact instants; changed account cannot save old form',
    (tester) async {
      final start = DateTime.utc(2026, 11, 1, 5, 45, 12),
          end = DateTime.utc(2026, 11, 1, 6, 15, 12);
      final oldTask = task.copyWith(startsAt: start, endsAt: end);
      final old = ControlledPlanTasks();
      await old.updateTask(oldTask);
      final next = InMemoryTaskRepository([task]);
      final container = ProviderContainer(
        overrides: [taskRepositoryProvider.overrideWithValue(old)],
      );
      addTearDown(container.dispose);
      Widget form() => UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: PlannerScheduleDialog(
              task: oldTask,
              date: DateTime.utc(2026, 11, 1),
              zone: 'America/New_York',
            ),
          ),
        ),
      );
      await tester.pumpWidget(form());
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextFormField>(field('Start time')).controller!.text,
        '01:45',
      );
      expect(
        tester.widget<TextFormField>(field('End time')).controller!.text,
        '01:15',
      );
      await tap(tester, 'Save plan');
      expect(old.writes, 1);
      expect(find.text('End must be later than start.'), findsNothing);
      expect((await old.fetchTasks(TaskMode.personal)).single.startsAt, start);
      expect((await old.fetchTasks(TaskMode.personal)).single.endsAt, end);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(form());
      await tester.pumpAndSettle();
      container.updateOverrides([
        taskRepositoryProvider.overrideWithValue(next),
      ]);
      await container.pump();
      await tester.pumpAndSettle();
      await tap(tester, 'Save plan');
      expect(find.textContaining('Your account changed'), findsOneWidget);
      expect(
        (await next.fetchTasks(TaskMode.personal)).single.startsAt,
        isNull,
      );
    },
  );

  testWidgets(
    'schedule validation, week navigation, reschedule and removal preserve task',
    (tester) async {
      final repo = InMemoryTaskRepository([task]);
      await flow.mount(tester, repo, path: '/personal/planner');
      await schedule(tester);
      await tester.enterText(field('End time'), '08:00');
      await tap(tester, 'Save plan');
      expect(find.text('End must be later than start.'), findsOneWidget);
      expect(
        (await repo.fetchTasks(TaskMode.personal)).single.startsAt,
        isNull,
      );
      await tester.enterText(field('End time'), '10:00');
      await tap(tester, 'Save plan');
      expect(find.byType(Dialog), findsNothing);
      expect(
        (await repo.fetchTasks(TaskMode.personal)).single.startsAt,
        DateTime.utc(2026, 12, 4, 9),
      );
      await tap(tester, 'Week');
      expect(find.byType(ChoiceChip), findsNWidgets(2));
      // Select the saved date through the date picker, independent of wall clock.
      await tap(tester, 'Go to date');
      await tester.tap(find.byIcon(Icons.edit_outlined));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '12/04/2026');
      await tap(tester, 'OK');
      await tap(tester, 'Reschedule');
      await tester.enterText(field('Start time'), '11:00');
      await tester.enterText(field('End time'), '12:00');
      await tap(tester, 'Save plan');
      expect(
        (await repo.fetchTasks(TaskMode.personal)).single.dueDate,
        '2027-01-01',
      );
      await tap(tester, 'Reschedule');
      await tap(tester, 'Remove time block');
      await tap(tester, 'Remove time block');
      final saved = (await repo.fetchTasks(TaskMode.personal)).single;
      expect(saved.startsAt, isNull);
      expect(saved.title, task.title);
      expect(find.text('Schedule'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pending save prevents duplicates, failure retains draft, retry succeeds',
    (tester) async {
      final repo = ControlledPlanTasks()
        ..gate = Completer<void>()
        ..error = const RepositoryFailure(FailureKind.network);
      await flow.mount(tester, repo, path: '/personal/planner');
      await schedule(tester);
      await tester.ensureVisible(find.text('Save plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save plan'));
      await tester.pump();
      expect(find.text('Saving plan…'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save plan'),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Save plan'));
      expect(repo.writes, 1);
      repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Cannot reach the service'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(field('Start time')).controller!.text,
        '09:00',
      );
      expect(
        (await repo.fetchTasks(TaskMode.personal)).single.startsAt,
        isNull,
      );
      repo.error = null;
      await tap(tester, 'Save plan');
      expect(repo.writes, 2);
      expect(find.byType(Dialog), findsNothing);
    },
  );

  testWidgets('cancel confirms dirty draft and Campus exposes no planner', (
    tester,
  ) async {
    final repo = InMemoryTaskRepository([task]);
    await flow.mount(tester, repo, path: '/personal/planner');
    await schedule(tester);
    await tester.enterText(field('Start time'), '07:00');
    await tap(tester, 'Cancel');
    expect(find.text('Discard schedule changes?'), findsOneWidget);
    await tap(tester, 'Keep editing');
    expect(find.byType(Dialog), findsOneWidget);
    await tap(tester, 'Cancel');
    await tap(tester, 'Discard changes');
    expect((await repo.fetchTasks(TaskMode.personal)).single.startsAt, isNull);
    flow.router(tester).go('/campus');
    await tester.pumpAndSettle();
    expect(find.text('Personal planner'), findsNothing);
    expect(find.text('Schedule'), findsNothing);
  });

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('planner and form scroll at 3x text in $theme', (tester) async {
      flow.viewport(tester, const Size(320, 700), 3);
      await flow.mount(
        tester,
        InMemoryTaskRepository([task]),
        path: '/personal/planner',
        theme: theme,
      );
      await tester.scrollUntilVisible(
        find.text('Schedule'),
        400,
        scrollable: find.byType(Scrollable).last,
      );
      await tap(tester, 'Schedule');
      await tester.scrollUntilVisible(
        find.text('Save plan'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
      expect(tester.takeException(), isNull);
      await tap(tester, 'Cancel');
    });
  }
}
