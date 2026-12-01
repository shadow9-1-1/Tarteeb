import 'task_mode.dart';

enum TaskPriority {
  low('Low'),
  normal('Normal'),
  high('High');

  const TaskPriority(this.label);
  final String label;
}

enum TaskStatus {
  toDo('To do'),
  inProgress('In progress'),
  completed('Completed');

  const TaskStatus(this.label);
  final String label;
}

/// Shared by the form and repository so whitespace-only titles cannot be saved.
String? validateTaskTitle(String? title) =>
    title == null || title.trim().isEmpty
    ? 'Enter a task title.'
    : title.trim().length > 160
    ? 'Use no more than 160 characters.'
    : null;

String? validateTaskNotes(String? notes) => (notes ?? '').trim().length > 10000
    ? 'Use no more than 10000 characters.'
    : null;

/// Immutable domain data with no Flutter, Riverpod, or Firebase dependencies.
class Task {
  const Task({
    required this.id,
    required this.title,
    required this.mode,
    this.notes = '',
    this.priority = TaskPriority.normal,
    TaskStatus status = TaskStatus.toDo,
    bool isCompleted = false,
  }) : status = isCompleted ? TaskStatus.completed : status;

  final String id, title, notes;
  final TaskMode mode;
  final TaskPriority priority;
  final TaskStatus status;

  bool get isCompleted => status == TaskStatus.completed;

  /// Identity and mode cannot change when editing.
  Task copyWith({
    String? title,
    String? notes,
    TaskPriority? priority,
    TaskStatus? status,
  }) => Task(
    id: id,
    title: title ?? this.title,
    mode: mode,
    notes: notes ?? this.notes,
    priority: priority ?? this.priority,
    status: status ?? this.status,
  );
}
