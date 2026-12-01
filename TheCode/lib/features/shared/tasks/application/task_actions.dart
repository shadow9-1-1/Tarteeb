import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/task.dart';
import '../domain/task_mode.dart';
import '../domain/task_repository.dart';
import 'task_providers.dart';
import '../../planning/application/planning_revision.dart';

final taskActionsProvider = Provider<TaskActions>(
  (ref) => TaskActions(ref.watch(taskRepositoryProvider), (mode) {
    if (ref.mounted) {
      ref.read(planningRevisionProvider(mode).notifier).changed();
    }
  }),
);

/// Mutation state belongs to the active form/control. Every successful write
/// refreshes just its mode, including any dashboard watching that collection.
class TaskActions {
  TaskActions(this._repository, this._onChanged);
  final TaskRepository _repository;
  final void Function(TaskMode) _onChanged;

  Future<Task> save({
    required TaskMode mode,
    required String title,
    required String notes,
    required TaskPriority priority,
    required TaskStatus status,
    Task? original,
    String? dueDate,
    bool dueDateChanged = false,
  }) async {
    if (original != null && original.mode != mode) {
      throw ArgumentError('A task cannot move between modes.');
    }
    final task = original == null
        ? await _repository.createTask(
            mode: mode,
            title: title,
            notes: notes,
            priority: priority,
            status: status,
            dueDate: dueDate,
          )
        : await _repository.updateTask(
            original.copyWith(
              title: title,
              notes: notes,
              priority: priority,
              status: status,
              dueDate: dueDateChanged ? dueDate : original.dueDate,
              clearDueDate: dueDateChanged && dueDate == null,
              clearDueAt: dueDateChanged,
            ),
          );
    _onChanged(mode);
    return task;
  }

  Future<Task> setStatus(Task task, TaskStatus status) async {
    final updated = await _repository.updateTask(task.copyWith(status: status));
    _onChanged(task.mode);
    return updated;
  }

  Future<void> delete(Task task) async {
    await _repository.deleteTask(task);
    _onChanged(task.mode);
  }
}
