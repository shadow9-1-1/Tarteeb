import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/task.dart';
import '../domain/task_mode.dart';
import '../domain/task_repository.dart';
import 'task_providers.dart';
import '../../planning/application/planning_revision.dart';
import '../../../../core/domain/field_validation.dart';
import '../../reminders/application/reminder_controller.dart';

final taskActionsProvider = Provider<TaskActions>(
  (ref) => TaskActions(
    ref.watch(taskRepositoryProvider),
    (mode) {
      if (ref.mounted) {
        ref.read(planningRevisionProvider(mode).notifier).changed();
      }
    },
    onReminderChange: (mode) async {
      if (ref.mounted) {
        await ref.read(reminderControllerProvider)?.sourceChanged(mode);
      }
    },
  ),
);

/// Mutation state belongs to the active form/control. Every successful write
/// refreshes just its mode, including any dashboard watching that collection.
class TaskActions {
  TaskActions(this._repository, this._onChanged, {this.onReminderChange});
  final Future<void> Function(TaskMode)? onReminderChange;
  final TaskRepository _repository;
  final void Function(TaskMode) _onChanged;

  Future<Task> schedule(Task task, DateTime? start, DateTime? end) async {
    if (task.mode != TaskMode.personal) {
      throw ArgumentError('Personal tasks only.');
    }
    final updated = await _repository.setPersonalSchedule(
      id: task.id,
      start: start,
      end: end,
    );
    await onReminderChange?.call(TaskMode.personal);
    _onChanged(TaskMode.personal);
    return updated;
  }

  Future<Task> save({
    required TaskMode mode,
    required String title,
    required String notes,
    required TaskPriority priority,
    required TaskStatus status,
    Task? original,
    String? dueDate,
    bool dueDateChanged = false,
    DateTime? startsAt,
    DateTime? endsAt,
    bool intervalChanged = false,
    TaskChecklist? checklist,
    TaskAttributes? attributes,
  }) async {
    if (original != null && original.mode != mode) {
      throw ArgumentError('A task cannot move between modes.');
    }
    if (mode != TaskMode.personal &&
        original?.isAssignment != true &&
        (checklist?.items.isNotEmpty ?? false)) {
      throw ArgumentError('Campus subtasks need an assignment.');
    }
    final start = original != null && !intervalChanged
        ? original.startsAt
        : startsAt;
    final end = original != null && !intervalChanged ? original.endsAt : endsAt;
    final error =
        validateTaskTitle(title) ??
        validateTaskNotes(notes) ??
        validateTaskDueDate(dueDate) ??
        validateTimeInterval(start, end);
    if (error != null) throw ArgumentError(error);
    final task = original == null
        ? await _repository.createTask(
            mode: mode,
            title: title,
            notes: notes,
            priority: priority,
            status: status,
            dueDate: dueDate,
            startsAt: start,
            endsAt: end,
            checklist: checklist ?? const TaskChecklist.empty(),
            attributes: attributes ?? const TaskAttributes.empty(),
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
              startsAt: start,
              endsAt: end,
              clearInterval: intervalChanged && start == null && end == null,
              checklist: checklist,
              attributes: attributes,
            ),
            expectedChecklist:
                checklist != null &&
                    !original.checklist.sameItems(checklist.items)
                ? original.checklist
                : null,
          );
    await onReminderChange?.call(mode);
    _onChanged(mode);
    return task;
  }

  Future<Task> setStatus(Task task, TaskStatus status) async {
    final updated = await _repository.setTaskStatus(
      id: task.id,
      mode: task.mode,
      status: status,
    );
    await onReminderChange?.call(task.mode);
    _onChanged(task.mode);
    return updated;
  }

  Future<Task> setChecklistItem(
    Task task,
    String itemId,
    bool completed,
  ) async {
    if (task.mode != TaskMode.personal && !task.isAssignment) {
      throw ArgumentError('Campus subtasks need an assignment.');
    }
    final updated = await _repository.setChecklistItem(
      id: task.id,
      mode: task.mode,
      itemId: itemId,
      completed: completed,
    );
    _onChanged(task.mode);
    return updated;
  }

  Future<void> delete(Task task) async {
    await _repository.deleteTask(task);
    await onReminderChange?.call(task.mode);
    _onChanged(task.mode);
  }
}
