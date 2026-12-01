import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/tasks/application/task_actions.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  test('actions preserve timed deadlines until explicitly changed and refresh only successful writes', () async {
    final instant = DateTime.utc(2026, 12, 1, 15);
    final repository = InMemoryTaskRepository([
      Task(
        id: 'random-id',
        title: 'Timed',
        mode: TaskMode.campus,
        dueAt: instant,
      ),
    ]);
    final changed = <TaskMode>[];
    final actions = TaskActions(repository, changed.add);
    var task = (await repository.fetchTasks(TaskMode.campus)).single;
    task = await actions.save(
      mode: task.mode,
      original: task,
      title: 'Renamed',
      notes: '',
      priority: TaskPriority.high,
      status: TaskStatus.inProgress,
    );
    expect(task.dueAt, instant);
    task = await actions.save(
      mode: task.mode,
      original: task,
      title: task.title,
      notes: '',
      priority: task.priority,
      status: task.status,
      dueDate: '2027-01-02',
      dueDateChanged: true,
    );
    expect(task.dueAt, isNull);
    expect(task.dueDate, '2027-01-02');
    task = await actions.setStatus(task, TaskStatus.completed);
    expect(task.dueDate, '2027-01-02');
    await actions.delete(task);
    expect(changed, List.filled(4, TaskMode.campus));
    await expectLater(actions.delete(task), throwsStateError);
    expect(changed, hasLength(4));
    await expectLater(
      actions.save(
        mode: TaskMode.personal,
        original: task,
        title: 'Move',
        notes: '',
        priority: task.priority,
        status: task.status,
      ),
      throwsArgumentError,
    );
    expect(changed, hasLength(4));
  });
}
