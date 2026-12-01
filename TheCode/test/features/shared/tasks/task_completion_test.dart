import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/planning/application/planning_revision.dart';
import 'package:tarteeb/features/shared/tasks/application/task_actions.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/application/task_status_view_model.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_deadline.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard.dart';

const sample = Task(
  id: 'opaque',
  title: 'Original',
  mode: TaskMode.campus,
  dueDate: '2026-12-01',
);

class PendingStatusTasks extends InMemoryTaskRepository {
  PendingStatusTasks() : super([sample]);
  Completer<void>? gate;
  Object? failure;
  int writes = 0;
  @override
  Future<Task> setTaskStatus({
    required String id,
    required TaskMode mode,
    required TaskStatus status,
  }) async {
    writes++;
    await gate?.future;
    if (failure != null) throw failure!;
    return super.setTaskStatus(id: id, mode: mode, status: status);
  }
}

void main() {
  test('an expired repository becomes status feedback instead of an unhandled error', () async {
    final container = ProviderContainer(
      overrides: [
        taskRepositoryProvider.overrideWith(
          (ref) => throw const RepositoryFailure(FailureKind.unauthenticated),
        ),
      ],
    );
    addTearDown(container.dispose);
    final provider = taskStatusViewModelProvider((sample.mode, sample.id));
    container.listen(provider, (_, _) {});
    expect(container.read(provider).hasError, isTrue);
    expect(
      await container
          .read(provider.notifier)
          .setStatus(sample, TaskStatus.completed),
      isNull,
    );
    expect(container.read(provider).hasError, isTrue);
    expect(container.read(planningRevisionProvider(sample.mode)), 0);
  });
  test('complete/reopen patches current status, preserves newer data and retries idempotently', () async {
    final repository = InMemoryTaskRepository([sample]);
    final changed = <TaskMode>[];
    final actions = TaskActions(repository, changed.add);
    final newer = await repository.updateTask(
      sample.copyWith(
        title: 'Edited elsewhere',
        notes: 'Keep',
        dueDate: '2026-12-09',
        priority: TaskPriority.high,
      ),
    );
    final done = await actions.setStatus(sample, TaskStatus.completed);
    expect(
      (done.title, done.notes, done.dueDate, done.priority),
      (newer.title, newer.notes, newer.dueDate, newer.priority),
    );
    expect(done.isCompleted, isTrue);
    expect(
      (await actions.setStatus(sample, TaskStatus.completed)).isCompleted,
      isTrue,
    );
    final reopened = await actions.setStatus(done, TaskStatus.toDo);
    expect(reopened.status, TaskStatus.toDo);
    expect(reopened.dueDate, newer.dueDate);
    expect(changed, List.filled(3, TaskMode.campus));
    await expectLater(
      repository.setTaskStatus(
        id: sample.id,
        mode: TaskMode.personal,
        status: TaskStatus.completed,
      ),
      throwsStateError,
    );
    await repository.deleteTask(reopened);
    await expectLater(
      actions.setStatus(reopened, TaskStatus.completed),
      throwsStateError,
    );
    expect(changed, hasLength(3));
  });

  test('overdue derives from instant/local day and completion without modifying status', () {
    final now = DateTime.utc(2026, 12, 1, 22);
    final today = DashboardCalculator.local(now, 'Africa/Cairo');
    expect(TaskDeadline.isOverdue(sample, now: now, today: today), isTrue);
    expect(
      TaskDeadline.isOverdue(
        sample,
        now: now.subtract(const Duration(seconds: 1)),
        today: DashboardCalculator.local(
          now.subtract(const Duration(seconds: 1)),
          'Africa/Cairo',
        ),
      ),
      isFalse,
    );
    expect(
      TaskDeadline.isOverdue(
        sample.copyWith(status: TaskStatus.completed),
        now: now,
        today: today,
      ),
      isFalse,
    );
    expect(sample.status, TaskStatus.toDo);
    final timed = Task(
      id: 'timed',
      title: 'Timed',
      mode: sample.mode,
      dueAt: now,
    );
    expect(TaskDeadline.isOverdue(timed, now: now, today: today), isFalse);
    expect(
      TaskDeadline.isOverdue(
        timed,
        now: now.add(const Duration(microseconds: 1)),
        today: today,
      ),
      isTrue,
    );
    expect(
      TaskDeadline.isOverdue(
        sample.copyWith(clearDueDate: true),
        now: now,
        today: today,
      ),
      isFalse,
    );
  });

  test('view model blocks duplicate writes, waits for acknowledgment and supports retry', () async {
    final repository = PendingStatusTasks()..gate = Completer<void>();
    final container = ProviderContainer(
      overrides: [taskRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    final provider = taskStatusViewModelProvider((sample.mode, sample.id));
    container.listen(provider, (_, _) {});
    final model = container.read(provider.notifier);
    final pending = model.setStatus(sample, TaskStatus.completed);
    expect(container.read(provider).isLoading, isTrue);
    expect(await model.setStatus(sample, TaskStatus.completed), isNull);
    expect(repository.writes, 1);
    expect(container.read(planningRevisionProvider(sample.mode)), 0);
    expect(
      (await repository.fetchTasks(sample.mode)).single.isCompleted,
      isFalse,
    );
    repository.failure = const RepositoryFailure(FailureKind.network);
    repository.gate!.complete();
    expect(await pending, isNull);
    expect(container.read(provider).hasError, isTrue);
    expect(container.read(planningRevisionProvider(sample.mode)), 0);
    repository.failure = null;
    final completed = await model.setStatus(sample, TaskStatus.completed);
    expect(completed!.isCompleted, isTrue);
    expect(container.read(planningRevisionProvider(sample.mode)), 1);
    expect(container.read(planningRevisionProvider(TaskMode.personal)), 0);
  });

  test('repository replacement discards late completion and never refreshes the new account', () async {
    final alice = PendingStatusTasks()..gate = Completer<void>();
    final bob = PendingStatusTasks();
    final container = ProviderContainer(
      overrides: [taskRepositoryProvider.overrideWithValue(alice)],
    );
    addTearDown(container.dispose);
    final provider = taskStatusViewModelProvider((sample.mode, sample.id));
    container.listen(provider, (_, _) {});
    final pending = container
        .read(provider.notifier)
        .setStatus(sample, TaskStatus.completed);
    container.updateOverrides([taskRepositoryProvider.overrideWithValue(bob)]);
    await container.pump();
    expect(container.read(provider).isLoading, isFalse);
    alice.gate!.complete();
    expect(await pending, isNull);
    expect(container.read(provider).asData?.value, isNull);
    expect(container.read(planningRevisionProvider(sample.mode)), 0);
    expect(bob.writes, 0);
    expect((await bob.fetchTasks(sample.mode)).single.isCompleted, isFalse);
  });
}
