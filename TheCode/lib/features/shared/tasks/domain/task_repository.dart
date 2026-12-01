import 'task.dart';
import 'task_mode.dart';

/// Reads and writes are scoped to a mode. Failures never become empty successes.
/// Resolve a mutation only after its adapter accepts it. The demo adapter is
/// session-only; the Firebase adapter awaits server acknowledgment.
abstract interface class TaskRepository {
  Future<List<Task>> fetchTasks(TaskMode mode);

  Future<Task> createTask({
    required TaskMode mode,
    required String title,
    String notes = '',
    TaskPriority priority = TaskPriority.normal,
    TaskStatus status = TaskStatus.toDo,
    String? dueDate,
    DateTime? startsAt,
    DateTime? endsAt,
  });

  /// Reject missing tasks and IDs belonging to another mode.
  Future<Task> updateTask(Task task);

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
