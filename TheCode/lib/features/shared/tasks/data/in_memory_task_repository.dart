import '../domain/task.dart';
import '../domain/task_mode.dart';
import '../domain/task_repository.dart';

/// Session-only storage. Inputs and returned snapshots cannot mutate the store.
class InMemoryTaskRepository implements TaskRepository {
  InMemoryTaskRepository(Iterable<Task> tasks) : _tasks = List.of(tasks);

  final List<Task> _tasks;
  int _nextId = 1;

  @override
  Future<List<Task>> fetchTasks(TaskMode mode) async =>
      List.unmodifiable(_tasks.where((task) => task.mode == mode));

  @override
  Future<Task> createTask({
    required TaskMode mode,
    required String title,
    String notes = '',
    TaskPriority priority = TaskPriority.normal,
    TaskStatus status = TaskStatus.toDo,
    String? dueDate,
  }) async {
    _validate(title, notes, dueDate);
    String id;
    do {
      id = 'mock-${_nextId++}';
    } while (_tasks.any((task) => task.id == id));
    final task = Task(
      id: id,
      title: title.trim(),
      mode: mode,
      notes: notes.trim(),
      priority: priority,
      status: status,
      dueDate: dueDate,
    );
    _tasks.insert(0, task);
    return task;
  }

  @override
  Future<Task> updateTask(Task task) async {
    _validate(task.title, task.notes, task.dueDate);
    final index = _tasks.indexWhere(
      (stored) => stored.id == task.id && stored.mode == task.mode,
    );
    if (index < 0) throw StateError('Task not found in this mode.');
    final saved = task.copyWith(
      title: task.title.trim(),
      notes: task.notes.trim(),
    );
    _tasks[index] = saved;
    return saved;
  }

  @override
  Future<void> deleteTask(Task task) async {
    final index = _tasks.indexWhere(
      (stored) => stored.id == task.id && stored.mode == task.mode,
    );
    if (index < 0) throw StateError('Task not found in this mode.');
    _tasks.removeAt(index);
  }

  void _validate(String title, String notes, String? dueDate) {
    final error =
        validateTaskTitle(title) ??
        validateTaskNotes(notes) ??
        validateTaskDueDate(dueDate);
    if (error != null) throw ArgumentError(error);
  }
}
