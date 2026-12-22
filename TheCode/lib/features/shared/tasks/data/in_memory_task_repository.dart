import '../../calendar/domain/task_suggestion.dart';
import '../domain/task.dart';
import '../domain/task_mode.dart';
import '../domain/task_repository.dart';
import '../../../../core/domain/field_validation.dart';
import '../../../../core/domain/repository_failure.dart';

/// Session-only storage. Inputs and returned snapshots cannot mutate the store.
class InMemoryTaskRepository implements TaskRepository {
  InMemoryTaskRepository(Iterable<Task> tasks, {DateTime Function()? clock})
    : _tasks = List.of(tasks),
      _clock = clock ?? DateTime.now;
  final DateTime Function() _clock;

  final List<Task> _tasks;
  int _nextId = 1;
  int _revision = 0;
  DateTime get _stamp =>
      DateTime.utc(2026).add(Duration(microseconds: ++_revision));

  @override
  Future<Task> setPersonalProject({
    required String id,
    required String? expectedProjectId,
    required String? projectId,
  }) async {
    final index = _tasks.indexWhere(
      (t) => t.id == id && t.mode == TaskMode.personal,
    );
    if (index < 0) throw const RepositoryFailure(FailureKind.notFound);
    final current = _tasks[index];
    if (current.projectId == projectId) return current;
    if (current.projectId != expectedProjectId) {
      throw const RepositoryFailure(FailureKind.conflict);
    }
    return _tasks[index] = current.copyWith(
      projectId: projectId,
      clearProject: projectId == null,
    );
  }

  @override
  Future<void> applySuggestion(TaskSuggestion suggestion) async {
    if (suggestion.ownerId != 'demo') {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    final index = _tasks.indexWhere(suggestion.matches);
    if (index < 0) throw const RepositoryFailure(FailureKind.conflict);
    final saved = _tasks[index];
    _tasks[index] = saved.copyWith(
      startsAt: suggestion.start,
      endsAt: suggestion.end,
      revision: saved.repeat == null ? null : _stamp,
    );
  }

  @override
  Future<Task> setPersonalSchedule({
    required String id,
    required DateTime? start,
    required DateTime? end,
  }) async {
    final error = validateTimeInterval(start, end);
    if (error != null) throw ArgumentError(error);
    final index = _tasks.indexWhere(
      (t) => t.id == id && t.mode == TaskMode.personal,
    );
    if (index < 0) throw const RepositoryFailure(FailureKind.notFound);
    final current = _tasks[index];
    final updated = current.copyWith(
      startsAt: start?.toUtc(),
      endsAt: end?.toUtc(),
      clearInterval: start == null,
    );
    _tasks[index] = updated;
    return updated;
  }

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
    TaskRepeat? repeat,
    DateTime? startsAt,
    DateTime? endsAt,
    TaskChecklist checklist = const TaskChecklist.empty(),
    TaskAttributes attributes = const TaskAttributes.empty(),
  }) async {
    _validate(title, notes, dueDate, startsAt, endsAt);
    if (repeat != null &&
        (mode != TaskMode.personal ||
            dueDate == null ||
            !repeat.schedule.includes(dueDate) ||
            repeat.completed.contains(dueDate) !=
                (status == TaskStatus.completed))) {
      throw const RepositoryFailure(FailureKind.invalidData);
    }
    if (mode != TaskMode.personal && checklist.items.isNotEmpty) {
      throw const RepositoryFailure(FailureKind.invalidData);
    }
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
      completedAt: status == TaskStatus.completed ? _clock().toUtc() : null,
      dueDate: dueDate,
      repeat: repeat,
      revision: repeat == null ? null : _stamp,
      startsAt: startsAt?.toUtc(),
      endsAt: endsAt?.toUtc(),
      checklist: checklist,
      attributes: attributes,
    );
    _tasks.insert(0, task);
    return task;
  }

  @override
  Future<Task> updateTask(Task task, {TaskChecklist? expectedChecklist}) async {
    _validate(task.title, task.notes, task.dueDate, task.startsAt, task.endsAt);
    final index = _tasks.indexWhere(
      (stored) => stored.id == task.id && stored.mode == task.mode,
    );
    if (index < 0) throw StateError('Task not found in this mode.');
    final stored = _tasks[index];
    if ((task.repeat != null || stored.repeat != null) &&
        task.revision != stored.revision) {
      throw const RepositoryFailure(FailureKind.conflict);
    }
    if (task.repeat != null &&
        (task.mode != TaskMode.personal ||
            task.dueDate == null ||
            !task.repeat!.schedule.includes(task.dueDate!) ||
            task.repeat!.completed.contains(task.dueDate) !=
                task.isCompleted)) {
      throw const RepositoryFailure(FailureKind.invalidData);
    }
    final current = task.dueDate == null ? stored : stored.onDay(task.dueDate!);
    if (task.courseId != current.courseId ||
        (task.mode != TaskMode.personal &&
            !current.isAssignment &&
            task.checklist.items.isNotEmpty)) {
      throw const RepositoryFailure(FailureKind.invalidData);
    }
    if (expectedChecklist != null &&
        !current.checklist.sameItems(expectedChecklist.items) &&
        !current.checklist.sameItems(task.checklist.items)) {
      throw const RepositoryFailure(FailureKind.conflict);
    }
    final saved = task.copyWith(
      revision: task.repeat != null || stored.repeat != null ? _stamp : null,
      projectId: current.projectId,
      clearProject: current.projectId == null,
      completedAt: task.status == TaskStatus.completed
          ? current.isCompleted
                ? current.completedAt
                : _clock().toUtc()
          : null,
      clearCompletedAt:
          task.status != TaskStatus.completed ||
          current.isCompleted && current.completedAt == null,
      title: task.title.trim(),
      notes: task.notes.trim(),
      startsAt: task.startsAt?.toUtc(),
      endsAt: task.endsAt?.toUtc(),
      checklist: expectedChecklist == null ? current.checklist : task.checklist,
    );
    _tasks[index] = saved;
    return saved;
  }

  @override
  Future<Task> setChecklistItem({
    TaskMode mode = TaskMode.personal,
    required String id,
    required String itemId,
    required bool completed,
  }) async {
    final index = _tasks.indexWhere(
      (task) =>
          task.id == id &&
          task.mode == mode &&
          (mode == TaskMode.personal || task.isAssignment),
    );
    if (index < 0 ||
        !_tasks[index].checklist.items.any((item) => item.id == itemId)) {
      throw const RepositoryFailure(FailureKind.notFound);
    }
    final current = _tasks[index];
    final updated = current.copyWith(
      checklist: TaskChecklist(
        current.checklist.items.map(
          (item) =>
              item.id == itemId ? item.copyWith(isCompleted: completed) : item,
        ),
      ),
    );
    _tasks[index] = updated;
    return updated;
  }

  @override
  Future<void> deleteTask(Task task) async {
    final index = _tasks.indexWhere(
      (stored) => stored.id == task.id && stored.mode == task.mode,
    );
    if (index < 0) throw StateError('Task not found in this mode.');
    _tasks.removeAt(index);
  }

  @override
  Future<Task> setTaskStatus({
    required String id,
    required TaskMode mode,
    required TaskStatus status,
  }) async {
    final index = _tasks.indexWhere(
      (task) => task.id == id && task.mode == mode,
    );
    if (index < 0) throw StateError('Task not found in this mode.');
    final current = _tasks[index];
    final updated = current.copyWith(
      status: status,
      repeat: current.repeat?.record(
        current.dueDate!,
        status == TaskStatus.completed,
      ),
      revision: current.repeat == null ? null : _stamp,
      completedAt: status == TaskStatus.completed && !current.isCompleted
          ? _clock().toUtc()
          : current.completedAt,
    );
    _tasks[index] = updated;
    return updated;
  }

  void _validate(
    String title,
    String notes,
    String? dueDate,
    DateTime? start,
    DateTime? end,
  ) {
    final error =
        validateTaskTitle(title) ??
        validateTaskNotes(notes) ??
        validateTaskDueDate(dueDate) ??
        validateTimeInterval(start, end);
    if (error != null) throw ArgumentError(error);
  }
}
