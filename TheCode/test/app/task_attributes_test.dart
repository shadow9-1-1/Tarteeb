import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/widgets/app_text_field.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';

import '../support/navigation.dart';
import 'task_flow_test.dart' as flow;
import 'task_validation_test.dart' show field;

void main() {
  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets(
      '$theme attributes fit large text; removing then adding tags preserves drafts',
      (tester) async {
        flow.viewport(tester, const Size(320, 568), 3);
        final repository = InMemoryTaskRepository([
          Task(
            id: 'extended',
            title: 'Task',
            mode: TaskMode.campus,
            attributes: TaskAttributes(
              category: 'x' * 80,
              tags: ['a' * 32, 'b' * 32],
              estimatedMinutes: 1440,
            ),
          ),
        ]);
        await flow.mount(
          tester,
          repository,
          path: '/campus/tasks/extended',
          theme: theme,
        );
        await tester.scrollUntilVisible(
          flow.action('Edit task'),
          300,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 40,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tapVisible(tester, flow.action('Edit task'));
        await tester.scrollUntilVisible(
          find.text('Remove tag 1'),
          300,
          scrollable: find.byType(Scrollable).first,
          maxScrolls: 60,
        );
        await tester.pumpAndSettle();
        await tapVisible(tester, find.text('Remove tag 1'));
        await tapVisible(tester, find.text('Add tag'));
        await tester.ensureVisible(field('Tag 2'));
        await tester.enterText(field('Tag 2'), 'new tag');
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextFormField>(field('Tag 1')).initialValue,
          'b' * 32,
        );
        await tapVisible(tester, flow.action('Cancel'));
        expect(find.text('Discard changes?'), findsOneWidget);
        await tapVisible(tester, find.text('Keep editing'));
        await tapVisible(tester, flow.action('Save changes'));
        expect((await repository.fetchTasks(TaskMode.campus)).single.tags, [
          'b' * 32,
          'new tag',
        ]);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final mode in TaskMode.values) {
    testWidgets(
      '${mode.name} extended fields validate, retry, reload and clear',
      (tester) async {
        flow.viewport(tester, const Size(400, 800));
        final repository = flow.FailingWrites();
        await flow.mount(tester, repository, path: '/${mode.name}/tasks/new');
        Future<void> enter(String label, String value) async {
          await tester.ensureVisible(field(label));
          await tester.enterText(field(label), value);
          await tester.pumpAndSettle();
        }

        await enter('Task title', 'Extended task');
        await enter('Category (optional)', ' Study ');
        await tapVisible(tester, find.text('Add tag'));
        await enter('Tag 1', 'exam, prep');
        await tapVisible(tester, find.text('Add tag'));
        await enter('Tag 2', 'exam, prep');
        await enter('Estimated effort (minutes, optional)', '0');
        await tapVisible(tester, flow.action('Create task'));
        expect(repository.creates, 0);
        expect(find.text('Each tag must be unique.'), findsOneWidget);
        expect(
          find.text('Enter a whole number from 1 to 1440 minutes.'),
          findsOneWidget,
        );
        await enter('Tag 2', 'reading');
        await enter('Estimated effort (minutes, optional)', '45');
        await enter('Description (optional)', 'Read chapter two');
        await enter('Start date', '2026-12-08');
        await enter('Start time', '10:00');
        await enter('End date', '2026-12-08');
        await enter('End time', '11:00');
        repository.pending = Completer<void>();
        await tester.ensureVisible(flow.action('Create task'));
        await tester.pumpAndSettle();
        await tester.tap(flow.action('Create task'));
        await tester.pump();
        expect(find.text('Saving task'), findsOneWidget);
        expect(
          tester
              .widgetList<AppTextField>(find.byType(AppTextField))
              .every((field) => !field.enabled),
          isTrue,
        );
        repository.pending!.complete();
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Your changes are still here'),
          findsOneWidget,
        );
        expect(
          tester
              .widget<TextFormField>(field('Category (optional)'))
              .controller!
              .text,
          ' Study ',
        );
        repository.fail = false;
        await tapVisible(tester, flow.action('Create task'));
        expect(repository.creates, 2);
        final task = (await repository.fetchTasks(mode)).single;
        flow.router(tester).go('/${mode.name}/tasks/${task.id}');
        await tester.pumpAndSettle();
        expect(find.text('Category: Study'), findsOneWidget);
        expect(find.text('exam, prep'), findsOneWidget);
        expect(find.text('Estimated effort: 45 minutes'), findsOneWidget);
        expect(find.text('Read chapter two'), findsOneWidget);
        expect(find.textContaining('Starts 2026-12-08 10:00'), findsOneWidget);
        await tapVisible(tester, flow.action('Edit task'));
        expect(
          tester
              .widget<TextFormField>(
                field('Estimated effort (minutes, optional)'),
              )
              .controller!
              .text,
          '45',
        );
        await enter('Category (optional)', '');
        await tapVisible(tester, find.text('Remove tag 1'));
        expect(
          tester.widget<TextFormField>(field('Tag 1')).initialValue,
          'reading',
        );
        await tapVisible(tester, find.text('Remove tag 1'));
        await enter('Estimated effort (minutes, optional)', '');
        await enter('Description (optional)', '');
        await tapVisible(tester, flow.action('Save changes'));
        final cleared = (await repository.fetchTasks(mode)).single;
        expect(cleared.category, isNull);
        expect(cleared.tags, isEmpty);
        expect(cleared.estimatedMinutes, isNull);
        expect(cleared.startsAt, task.startsAt);
        expect(find.text('No description yet.'), findsOneWidget);
        final other = mode == TaskMode.campus
            ? TaskMode.personal
            : TaskMode.campus;
        flow.router(tester).go('/${other.name}/tasks/${task.id}');
        await tester.pumpAndSettle();
        expect(find.text('Task not found'), findsOneWidget);
        expect(find.text('Extended task'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
