import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  test(
    'due dates validate calendar days, allow overdue and can be cleared',
    () async {
      final repository = InMemoryTaskRepository([]);
      for (final date in [
        '2026-02-29',
        '2026-04-31',
        '0000-01-01',
        '2026-1-01',
        'bad',
      ]) {
        await expectLater(
          repository.createTask(
            mode: TaskMode.personal,
            title: 'Invalid date',
            dueDate: date,
          ),
          throwsArgumentError,
        );
      }
      final task = await repository.createTask(
        mode: TaskMode.personal,
        title: 'Overdue',
        dueDate: '2024-02-29',
      );
      expect(task.dueDate, '2024-02-29');
      expect(task.copyWith(status: TaskStatus.completed).dueDate, task.dueDate);
      final updated = await repository.updateTask(
        task.copyWith(dueDate: '2026-12-31'),
      );
      expect(updated.dueDate, '2026-12-31');
      await repository.updateTask(updated.copyWith(clearDueDate: true));
      expect(
        (await repository.fetchTasks(TaskMode.personal)).single.dueDate,
        isNull,
      );
      await expectLater(
        repository.updateTask(task.copyWith(dueDate: '2026-13-01')),
        throwsArgumentError,
      );
      await expectLater(
        repository.updateTask(task.copyWith(notes: 'x' * 10001)),
        throwsArgumentError,
      );
    },
  );

  test('delete uses explicit mode, rejects missing records and preserves snapshots', () async {
    final repository = InMemoryTaskRepository([]);
    final campus = await repository.createTask(
      mode: TaskMode.campus,
      title: 'Same title',
    );
    final personal = await repository.createTask(
      mode: TaskMode.personal,
      title: 'Same title',
    );
    final before = await repository.fetchTasks(TaskMode.campus);
    await expectLater(
      repository.deleteTask(
        Task(id: campus.id, title: campus.title, mode: TaskMode.personal),
      ),
      throwsStateError,
    );
    await repository.deleteTask(campus);
    expect(await repository.fetchTasks(TaskMode.campus), isEmpty);
    expect(await repository.fetchTasks(TaskMode.personal), [personal]);
    expect(before, [campus]);
    await expectLater(repository.deleteTask(campus), throwsStateError);
    await expectLater(repository.updateTask(campus), throwsStateError);
  });

  test(
    'create validates titles, trims input and keeps modes separate',
    () async {
      final repository = InMemoryTaskRepository([]);
      for (final title in ['', '  \n\t ']) {
        await expectLater(
          repository.createTask(mode: TaskMode.personal, title: title),
          throwsArgumentError,
        );
      }
      final task = await repository.createTask(
        mode: TaskMode.personal,
        title: '  Buy groceries  ',
        notes: '  Oats and fruit  ',
        priority: TaskPriority.high,
        status: TaskStatus.inProgress,
      );
      expect(task.title, 'Buy groceries');
      expect(task.notes, 'Oats and fruit');
      expect(task.priority, TaskPriority.high);
      expect(task.status, TaskStatus.inProgress);
      expect(await repository.fetchTasks(TaskMode.personal), [task]);
      expect(await repository.fetchTasks(TaskMode.campus), isEmpty);
    },
  );

  test('updates preserve identity, reject wrong mode and leave old snapshots intact', () async {
    final repository = InMemoryTaskRepository([]);
    final task = await repository.createTask(
      mode: TaskMode.campus,
      title: 'Draft report',
    );
    final before = await repository.fetchTasks(TaskMode.campus);
    await expectLater(
      repository.updateTask(task.copyWith(title: '   ')),
      throwsArgumentError,
    );
    await expectLater(
      repository.updateTask(
        Task(id: task.id, title: 'Wrong mode', mode: TaskMode.personal),
      ),
      throwsStateError,
    );
    await expectLater(
      repository.updateTask(
        const Task(id: 'missing', title: 'Missing', mode: TaskMode.campus),
      ),
      throwsStateError,
    );
    final saved = await repository.updateTask(
      task.copyWith(
        title: '  Submit report  ',
        priority: TaskPriority.low,
        status: TaskStatus.completed,
        notes: 'Add references',
      ),
    );
    expect(saved.id, task.id);
    expect(saved.mode, task.mode);
    expect(saved.title, 'Submit report');
    expect(saved.isCompleted, isTrue);
    expect(before.single.title, 'Draft report');
    expect(before.single.isCompleted, isFalse);
    expect((await repository.fetchTasks(TaskMode.campus)).single, saved);
    expect(() => before.clear(), throwsUnsupportedError);
  });

  test('IDs are unique across rapid creates and existing fixtures', () async {
    final repository = InMemoryTaskRepository([
      const Task(id: 'mock-1', title: 'Existing', mode: TaskMode.personal),
    ]);
    final created = await Future.wait([
      for (var i = 0; i < 10; i++)
        repository.createTask(mode: TaskMode.values[i % 2], title: 'Task $i'),
    ]);
    expect(created.map((task) => task.id).toSet(), hasLength(10));
    expect(created.any((task) => task.id == 'mock-1'), isFalse);
  });
}
