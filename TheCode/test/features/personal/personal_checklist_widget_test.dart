import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../app/task_flow_test.dart' as flow;
import '../../support/navigation.dart';
import 'personal_checklist_test.dart' show checklist;

class ControlledChecklistTasks extends InMemoryTaskRepository {
  ControlledChecklistTasks()
    : super([
        Task(
          id: 'personal',
          title: 'Daily checklist',
          mode: TaskMode.personal,
          dueDate: '2026-12-04',
          checklist: checklist(),
        ),
      ]);
  Completer<void>? gate;
  Object? error;
  int writes = 0;
  @override
  Future<Task> setChecklistItem({
    TaskMode mode = TaskMode.personal,
    required String id,
    required String itemId,
    required bool completed,
  }) async {
    writes++;
    await gate?.future;
    if (error != null) throw error!;
    return super.setChecklistItem(
      mode: mode,
      id: id,
      itemId: itemId,
      completed: completed,
    );
  }
}

void main() {
  testWidgets(
    'create dated checklist, validate blank step, edit, remove, toggle and delete',
    (tester) async {
      final repository = InMemoryTaskRepository([]);
      await flow.mount(tester, repository, path: '/personal/tasks/new');
      await tester.enterText(find.byType(TextFormField).first, 'Pack for trip');
      await tester.enterText(find.byType(TextFormField).at(1), '2026-12-04');
      await tapVisible(tester, find.text('Add checklist item'));
      await tapVisible(tester, flow.action('Create task'));
      expect(find.text('Enter a checklist item.'), findsOneWidget);
      expect(await repository.fetchTasks(TaskMode.personal), isEmpty);
      await tester.enterText(find.byType(TextFormField).last, 'Passport');
      await tapVisible(tester, find.text('Add checklist item'));
      await tester.enterText(find.byType(TextFormField).last, 'Tickets');
      await tapVisible(tester, flow.action('Create task'));
      await tapVisible(tester, find.text('All dates'));
      await tester.scrollUntilVisible(
        find.text('0 of 2 checklist items complete'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('0 of 2 checklist items complete'), findsOneWidget);
      await tapVisible(tester, find.text('Pack for trip'));
      await tapVisible(tester, find.text('Passport'));
      expect(find.text('1 of 2 checklist items complete'), findsOneWidget);
      await tapVisible(tester, flow.action('Edit task'));
      await tapVisible(tester, find.text('Remove item 2'));
      await tester.enterText(find.byType(TextFormField).last, 'Valid passport');
      await tapVisible(tester, flow.action('Save changes'));
      expect(find.text('1 of 1 checklist items complete'), findsOneWidget);
      expect(find.text('Tickets'), findsNothing);
      final saved = (await repository.fetchTasks(TaskMode.personal)).single;
      expect(saved.status, TaskStatus.toDo);
      expect(saved.dueDate, '2026-12-04');
      await tapVisible(tester, find.text('Valid passport'));
      expect(find.text('0 of 1 checklist items complete'), findsOneWidget);
      await tapVisible(tester, flow.action('Delete task'));
      await tapVisible(
        tester,
        find.widgetWithText(FilledButton, 'Delete task'),
      );
      expect(await repository.fetchTasks(TaskMode.personal), isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'item save disables duplicate taps, retains acknowledged state on failure and retries',
    (tester) async {
      final repository = ControlledChecklistTasks()..gate = Completer<void>();
      await flow.mount(tester, repository, path: '/personal/tasks/personal');
      await tester.ensureVisible(find.text('First step'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('First step'));
      await tester.pump();
      expect(find.text('Saving checklist'), findsOneWidget);
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('checklist-first')),
            )
            .value,
        false,
      );
      expect(
        tester
            .widget<CheckboxListTile>(
              find.byKey(const ValueKey('checklist-first')),
            )
            .onChanged,
        isNull,
      );
      await tester.tap(find.text('First step'));
      expect(repository.writes, 1);
      repository.error = const RepositoryFailure(FailureKind.network);
      repository.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Your changes are not saved'), findsOneWidget);
      expect(find.text('0 of 2 checklist items complete'), findsOneWidget);
      repository.error = null;
      await tapVisible(tester, find.text('Retry checklist'));
      expect(find.text('1 of 2 checklist items complete'), findsOneWidget);
      expect(repository.writes, 2);
    },
  );

  testWidgets(
    'failed create retains dated checklist draft and cancellation asks before discarding',
    (tester) async {
      final repository = flow.FailingWrites();
      await flow.mount(tester, repository, path: '/personal/tasks/new');
      await tester.enterText(find.byType(TextFormField).first, 'Saved draft');
      await tester.enterText(find.byType(TextFormField).at(1), '2026-12-04');
      await tapVisible(tester, find.text('Add checklist item'));
      await tester.enterText(find.byType(TextFormField).last, 'Draft step');
      await tapVisible(tester, flow.action('Create task'));
      expect(
        find.textContaining('Your changes are still here'),
        findsOneWidget,
      );
      await tapVisible(tester, flow.action('Cancel'));
      expect(find.text('Discard changes?'), findsOneWidget);
      await tapVisible(tester, find.text('Keep editing'));
      repository.fail = false;
      await tapVisible(tester, flow.action('Create task'));
      final saved = (await repository.fetchTasks(TaskMode.personal)).single;
      expect(saved.checklist.items.single.title, 'Draft step');
      expect(saved.dueDate, '2026-12-04');
    },
  );

  testWidgets('Campus forms and details never expose checklist controls', (
    tester,
  ) async {
    final repository = InMemoryTaskRepository([
      const Task(id: 'campus', title: 'Campus', mode: TaskMode.campus),
    ]);
    await flow.mount(tester, repository, path: '/campus/tasks/new');
    expect(find.text('Checklist'), findsNothing);
    flow.router(tester).go('/campus/tasks/campus');
    await tester.pumpAndSettle();
    expect(find.text('Checklist'), findsNothing);
    expect(find.text('Add checklist item'), findsNothing);
  });

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets(
      'checklist form/detail fit narrow screens at 3x scale: $theme',
      (tester) async {
        flow.viewport(tester, const Size(320, 700), 3);
        final repository = ControlledChecklistTasks();
        await flow.mount(
          tester,
          repository,
          path: '/personal/tasks/personal',
          theme: theme,
        );
        await tester.scrollUntilVisible(
          flow.action('Edit task'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tapVisible(tester, flow.action('Edit task'));
        await tester.scrollUntilVisible(
          find.text('Add checklist item'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
