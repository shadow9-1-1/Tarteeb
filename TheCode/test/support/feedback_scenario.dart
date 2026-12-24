import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/widgets/app_button.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import 'navigation.dart';

/// Deterministic transport faults exercise the real routes and form on both
/// the widget harness and a native device, without depending on an outage.
class FeedbackScenarioTasks extends InMemoryTaskRepository {
  FeedbackScenarioTasks() : super([]);
  final initialRead = Completer<void>();
  bool failRead = true, failWrite = true;
  int writes = 0;

  @override
  Future<List<Task>> fetchTasks(TaskMode mode) async {
    await initialRead.future;
    if (failRead) throw const RepositoryFailure(FailureKind.network);
    return super.fetchTasks(mode);
  }

  @override
  Future<Task> createTask({
    required TaskMode mode,
    required String title,
    String notes = '',
    TaskPriority priority = TaskPriority.normal,
    TaskStatus status = TaskStatus.toDo,
    String? dueDate,
    TaskRepeat? repeat,
    DateTime? startsAt,
    DateTime? endsAt,
    TaskChecklist checklist = const TaskChecklist.empty(),
    TaskAttributes attributes = const TaskAttributes.empty(),
  }) async {
    writes++;
    if (failWrite) throw const RepositoryFailure(FailureKind.network);
    return super.createTask(
      mode: mode,
      title: title,
      notes: notes,
      priority: priority,
      status: status,
      dueDate: dueDate,
      repeat: repeat,
      startsAt: startsAt,
      endsAt: endsAt,
      checklist: checklist,
      attributes: attributes,
    );
  }
}

Future<void> verifyFeedbackScenario(WidgetTester tester) async {
  final repository = FeedbackScenarioTasks();
  final navigation = await readyNavigation();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [taskRepositoryProvider.overrideWithValue(repository)],
      child: TarteebApp(
        navigation: navigation,
        initialLocation: '/personal/tasks',
      ),
    ),
  );
  await tester.pump();
  expect(find.text('Loading tasks'), findsOneWidget);
  repository.initialRead.complete();
  await tester.pumpAndSettle();
  expect(find.textContaining('Check your connection'), findsOneWidget);
  expect(find.text('No tasks to show'), findsNothing);
  repository.failRead = false;
  await tapVisible(tester, find.text('Retry'));
  expect(find.text('No tasks to show'), findsOneWidget);

  await tapVisible(tester, find.byTooltip('Add'));
  await tapVisible(tester, find.widgetWithText(ListTile, 'Add Task'));
  final save = find.widgetWithText(AppButton, 'Create task');
  await tapVisible(tester, save);
  expect(find.text('Enter a task title.'), findsOneWidget);
  expect(repository.writes, 0);
  final title = find.byType(TextFormField).first;
  await tester.enterText(title, 'Feedback scenario task');
  await tapVisible(tester, save);
  expect(find.textContaining('Your changes are not saved'), findsOneWidget);
  expect(find.text('Feedback scenario task'), findsOneWidget);
  expect(find.text('Task created.'), findsNothing);
  expect(
    tester
        .widget<EditableText>(find.byType(EditableText).first)
        .focusNode
        .hasFocus,
    isFalse,
  );
  expect(repository.writes, 1);
  expect(await repository.fetchTasks(TaskMode.campus), isEmpty);

  repository.failWrite = false;
  await tapVisible(tester, save);
  expect(find.text('Task created.'), findsOneWidget);
  expect(repository.writes, 2);
  expect(await repository.fetchTasks(TaskMode.personal), hasLength(1));
  await tapVisible(tester, find.byTooltip('Tools'));
  expect(find.text('Feedback scenario task'), findsNothing);
  await tapVisible(tester, find.byTooltip('Tasks'));
  expect(find.text('Task created.'), findsOneWidget);
  await tapVisible(tester, find.byTooltip('Dismiss confirmation'));
  expect(find.text('Task created.'), findsNothing);
  await tester.scrollUntilVisible(
    find.text('Feedback scenario task'),
    150,
    scrollable: find.byType(Scrollable).first,
  );
  await tapVisible(tester, find.text('Feedback scenario task'));
  expect(find.text('Feedback scenario task'), findsOneWidget);
  expect(find.text('Task created.'), findsNothing);
  expect(await repository.fetchTasks(TaskMode.campus), isEmpty);
  expect(tester.takeException(), isNull);
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}
