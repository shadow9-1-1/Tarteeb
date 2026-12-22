import '../../calendar/domain/task_suggestion.dart';
import 'task.dart';
import 'task_mode.dart';

/// Reads and writes are scoped to a mode. Failures never become empty successes.
/// Resolve a mutation only after its adapter accepts it. The demo adapter is
/// session-only; the Firebase adapter awaits server acknowledgment.
abstract interface class TaskRepository {
  /// Commit only the reviewed task's interval if its saved state still matches.
  Future<void> applySuggestion(TaskSuggestion suggestion);

  /// Patch only the project link. Reject a stale move, but allow a retry of
  /// the same destination. Null removes membership without deleting the task.
  Future<Task> setPersonalProject({
    required String id,
    required String? expectedProjectId,
    required String? projectId,
  });

  /// Personal-only schedule patch. Null endpoints remove the block; deadlines,
  /// checklist and other task fields must retain their latest saved values.
  Future<Task> setPersonalSchedule({
    required String id,
    required DateTime? start,
    required DateTime? end,
  });
  Future<List<Task>> fetchTasks(TaskMode mode);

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
  });

  /// Reject missing tasks and IDs belonging to another mode.
  Future<Task> updateTask(Task task, {TaskChecklist? expectedChecklist});

  /// Idempotent update of one step against the latest saved parent.
  Future<Task> setChecklistItem({
    TaskMode mode = TaskMode.personal,
    required String id,
    required String itemId,
    required bool completed,
  });

  /// Sets an explicit status on the latest owner/mode-scoped record. Retries are
  /// idempotent and must not overwrite other fields from a stale UI snapshot.
  Future<Task> setTaskStatus({
    required String id,
    required TaskMode mode,
    required TaskStatus status,
  });

  /// Removes an active task from all views. Persistent storage uses archival.
  /// Reject missing, already deleted and wrong-mode IDs.
  Future<void> deleteTask(Task task);
}
