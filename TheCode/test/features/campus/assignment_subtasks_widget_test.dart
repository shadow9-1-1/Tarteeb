import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../app/task_flow_test.dart' as flow;
import '../../support/navigation.dart';

void main() {
  const assignment = Task(
    id: 'report',
    title: 'Write report',
    mode: TaskMode.campus,
    courseId: 'course-1',
  );
  testWidgets(
    'add steps to a legacy assignment, complete, rename, remove and reopen',
    (tester) async {
      final repo = InMemoryTaskRepository([assignment]);
      await flow.mount(tester, repo, path: '/campus/tasks/report');
      expect(find.text('Use Edit task to add subtasks.'), findsOneWidget);
      await tapVisible(tester, flow.action('Edit task'));
      await tapVisible(tester, find.text('Add subtask'));
      await tapVisible(tester, flow.action('Save changes'));
      expect(find.text('Enter a subtask title.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).last, 'Outline');
      await tapVisible(tester, find.text('Add subtask'));
      await tester.enterText(find.byType(TextFormField).last, 'Review');
      await tapVisible(tester, flow.action('Save changes'));
      expect(find.text('0 of 2 subtasks complete'), findsOneWidget);
      await tapVisible(tester, find.text('Review'));
      expect(find.text('1 of 2 subtasks complete'), findsOneWidget);
      final before = (await repo.fetchTasks(TaskMode.campus)).single;
      await tapVisible(tester, flow.action('Edit task'));
      await tapVisible(tester, find.text('Remove subtask 1'));
      await tester.enterText(find.byType(TextFormField).last, 'Final review');
      await tapVisible(tester, flow.action('Save changes'));
      expect(find.text('1 of 1 subtask complete'), findsOneWidget);
      final after = (await repo.fetchTasks(TaskMode.campus)).single;
      expect(after.checklist.items.single.id, before.checklist.items.last.id);
      expect(after.isCompleted, isFalse);
      await tapVisible(tester, find.text('Final review'));
      await tapVisible(tester, find.text('Back to Campus tasks'));
      expect(find.text('0 of 1 subtask complete'), findsOneWidget);
      await tapVisible(tester, find.text('Write report'));
      expect(find.text('Final review'), findsOneWidget);
      await tapVisible(tester, flow.action('Edit task'));
      await tapVisible(tester, find.text('Remove subtask 1'));
      await tapVisible(tester, flow.action('Save changes'));
      expect(find.text('Use Edit task to add subtasks.'), findsOneWidget);
    },
  );

  testWidgets(
    'only linked Campus tasks offer subtasks, including at large text sizes',
    (tester) async {
      flow.viewport(tester, const Size(320, 568), 2);
      final repo = InMemoryTaskRepository([
        assignment.copyWith(
          checklist: TaskChecklist(const [
            ChecklistItem(id: 'one', title: 'Review with the project group'),
          ]),
        ),
        const Task(id: 'other', title: 'General', mode: TaskMode.campus),
        const Task(id: 'private', title: 'Home', mode: TaskMode.personal),
      ]);
      await flow.mount(tester, repo, path: '/campus/tasks/report');
      await tapVisible(tester, find.text('Review with the project group'));
      expect(find.text('1 of 1 subtask complete'), findsOneWidget);
      for (final path in ['/campus/tasks/other', '/personal/tasks/private']) {
        flow.router(tester).go(path);
        await tester.pumpAndSettle();
        expect(find.text('Subtasks'), findsNothing);
        expect(find.text('Review with the project group'), findsNothing);
      }
      expect(tester.takeException(), isNull);
    },
  );
}
