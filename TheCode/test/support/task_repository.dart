import 'package:tarteeb/features/shared/calendar/domain/task_suggestion.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_repository.dart';

/// Read-path test doubles deliberately fail if a test unexpectedly mutates data.
abstract class ReadOnlyTaskRepository implements TaskRepository {
  @override
  Future<void> applySuggestion(TaskSuggestion suggestion) async =>
      throw UnsupportedError('This test double only supports reads.');

  @override
  Future<Task> setPersonalProject({
    required String id,
    required String? expectedProjectId,
    required String? projectId,
  }) async => throw UnsupportedError('This test double only supports reads.');

  @override
  Future<Task> setPersonalSchedule({
    required String id,
    required DateTime? start,
    required DateTime? end,
  }) async => throw UnsupportedError('This test double only supports reads.');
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
  }) async => throw UnsupportedError('This test double only supports reads.');

  @override
  Future<Task> updateTask(
    Task task, {
    TaskChecklist? expectedChecklist,
  }) async => throw UnsupportedError('This test double only supports reads.');

  @override
  Future<Task> setChecklistItem({
    TaskMode mode = TaskMode.personal,
    required String id,
    required String itemId,
    required bool completed,
  }) async => throw UnsupportedError('This test double only supports reads.');

  @override
  Future<Task> setTaskStatus({
    required String id,
    required TaskMode mode,
    required TaskStatus status,
  }) async => throw UnsupportedError('This test double only supports reads.');

  @override
  Future<void> deleteTask(Task task) async =>
      throw UnsupportedError('This test double only supports reads.');
}
