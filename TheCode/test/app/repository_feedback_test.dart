import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../support/navigation.dart';

class NetworkTasks extends InMemoryTaskRepository {
  NetworkTasks()
    : super([
        const Task(id: 'first', title: 'Existing task', mode: TaskMode.campus),
      ]);
  Object? readFailure, writeFailure;
  Completer<void>? readGate, writeGate;
  int creates = 0;
  @override
  Future<List<Task>> fetchTasks(TaskMode mode) async {
    await readGate?.future;
    if (readFailure != null) throw readFailure!;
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
    creates++;
    await writeGate?.future;
    if (writeFailure != null) throw writeFailure!;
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

  @override
  Future<Task> updateTask(Task task, {TaskChecklist? expectedChecklist}) async {
    await writeGate?.future;
    if (writeFailure != null) throw writeFailure!;
    return super.updateTask(task, expectedChecklist: expectedChecklist);
  }

  @override
  Future<Task> setTaskStatus({
    required String id,
    required TaskMode mode,
    required TaskStatus status,
  }) async {
    await writeGate?.future;
    if (writeFailure != null) throw writeFailure!;
    return super.setTaskStatus(id: id, mode: mode, status: status);
  }
}

void main() {
  Future<void> mount(
    WidgetTester tester,
    NetworkTasks repository,
    String path,
  ) async {
    tester.view.physicalSize = const Size(900, 1500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [taskRepositoryProvider.overrideWithValue(repository)],
        child: TarteebApp(
          navigation: await readyNavigation(),
          initialLocation: path,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'network failure stays on screen and Retry shows loading then data',
    (tester) async {
      final repository = NetworkTasks()
        ..readFailure = const RepositoryFailure(FailureKind.network);
      await mount(tester, repository, '/campus/tasks');
      expect(find.textContaining('Check your connection'), findsOneWidget);
      expect(tester.takeException(), isNull);
      repository.readFailure = null;
      repository.readGate = Completer<void>();
      await tester.tap(find.text('Retry'));
      await tester.pump();
      expect(find.text('Loading tasks'), findsOneWidget);
      expect(find.text('Existing task'), findsNothing);
      repository.readGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Existing task'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('permission errors do not offer a futile network retry', (
    tester,
  ) async {
    final repository = NetworkTasks()
      ..readFailure = const RepositoryFailure(FailureKind.forbidden);
    await mount(tester, repository, '/campus/tasks');
    expect(
      find.text('You do not have access to this information.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'unconfirmed create keeps draft and never emits a success or replays',
    (tester) async {
      final repository = NetworkTasks()..writeGate = Completer<void>();
      await mount(tester, repository, '/campus/tasks/new');
      await tester.enterText(find.byType(TextFormField).first, 'Keep my draft');
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.widgetWithText(FilledButton, 'Create task'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Create task'));
      await tester.pump();
      expect(find.text('Saving task'), findsOneWidget);
      expect(find.text('Task created.'), findsNothing);
      expect((await repository.fetchTasks(TaskMode.campus)), hasLength(1));
      repository.writeFailure = const RepositoryFailure(
        FailureKind.timeout,
        writeMayHaveCommitted: true,
      );
      repository.writeGate!.complete();
      await tester.pumpAndSettle();
      expect(
        find.textContaining('save could not be confirmed'),
        findsOneWidget,
      );
      expect(find.text('Keep my draft'), findsOneWidget);
      expect(find.text('Task created.'), findsNothing);
      expect(repository.creates, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'status stays unchanged while pending and changes only after acknowledgement',
    (tester) async {
      final repository = NetworkTasks()..writeGate = Completer<void>();
      await mount(tester, repository, '/campus/tasks/first');
      final completed = find.widgetWithText(ChoiceChip, 'Completed');
      await tester.tap(completed);
      await tester.pump();
      expect(tester.widget<ChoiceChip>(completed).selected, isFalse);
      expect(find.text('Updating status'), findsOneWidget);
      expect(find.text('Task marked completed.'), findsNothing);
      repository.writeGate!.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<ChoiceChip>(completed).selected, isTrue);
      expect(find.text('Task marked completed.'), findsOneWidget);
    },
  );
}
