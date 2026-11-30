import 'task.dart';
import 'task_mode.dart';

/// Reads and writes are scoped to a mode. Failures never become empty successes.
/// Resolve a mutation only after its adapter accepts it. The current in-memory
/// adapter is session-only; a future server adapter must await acknowledgment.
abstract interface class TaskRepository {
  Future<List<Task>> fetchTasks(TaskMode mode);

  Future<Task> createTask({
    required TaskMode mode,
    required String title,
    String notes = '',
    TaskPriority priority = TaskPriority.normal,
    TaskStatus status = TaskStatus.toDo,
  });

  /// Reject missing tasks and IDs belonging to another mode.
  Future<Task> updateTask(Task task);
}
