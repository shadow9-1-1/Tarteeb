import 'task_mode.dart';
import 'task_repeat.dart';
export 'task_repeat.dart';
import 'task_checklist.dart';
import 'task_attributes.dart';
export 'task_attributes.dart';
export 'task_checklist.dart';
import '../../../../core/domain/field_validation.dart';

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

/// Date-only deadlines stay on the selected calendar day in every time zone.
/// Past dates are valid: overdue is derived, not a validation failure.
String? validateTaskDueDate(String? value) => validateDate(value);

/// Immutable domain data with no Flutter, Riverpod, or Firebase dependencies.
class Task {
  const Task({
    required this.id,
    required this.title,
    required this.mode,
    this.courseId,
    this.projectId,
    this.notes = '',
    this.priority = TaskPriority.normal,
    this.dueDate,
    this.repeat,
    this.revision,
    this.dueAt,
    this.startsAt,
    this.endsAt,
    this.completedAt,
    this.checklist = const TaskChecklist.empty(),
    this.attributes = const TaskAttributes.empty(),
    TaskStatus status = TaskStatus.toDo,
    bool isCompleted = false,
  }) : assert(projectId == null || mode == TaskMode.personal),
       status = isCompleted ? TaskStatus.completed : status;

  final String id, title, notes;
  final TaskMode mode;
  final String? courseId;
  final String? projectId;
  bool get isAssignment => mode == TaskMode.campus && courseId != null;
  final TaskPriority priority;
  final TaskStatus status;
  final String? dueDate;
  final TaskRepeat? repeat;
  final DateTime? revision;
  final DateTime? dueAt;
  final DateTime? startsAt, endsAt;

  /// Last transition into Completed; null for undated legacy completions.
  final DateTime? completedAt;
  final TaskChecklist checklist;
  final TaskAttributes attributes;
  String get description => notes;
  String? get category => attributes.category;
  List<String> get tags => attributes.tags;
  int? get estimatedMinutes => attributes.estimatedMinutes;

  String? get editableDueDate =>
      repeat?.start ??
      dueDate ??
      dueAt?.toLocal().toIso8601String().substring(0, 10);

  /// Show the current occurrence or the first one if the series hasn't begun.
  /// A saved time block stays attached to its original instant.
  Task onDay(String today) {
    final rule = repeat;
    if (rule == null) return this;
    final date = rule.activeDate(today);
    if (date == dueDate) return this;
    return copyWith(
      dueDate: date,
      status: rule.completed.contains(date)
          ? TaskStatus.completed
          : TaskStatus.toDo,
      clearCompletedAt: true,
      checklist: TaskChecklist(
        checklist.items.map((i) => i.copyWith(isCompleted: false)),
      ),
    );
  }

  bool get isCompleted => status == TaskStatus.completed;

  /// Identity and mode cannot change when editing.
  Task copyWith({
    TaskRepeat? repeat,
    bool clearRepeat = false,
    DateTime? revision,
    String? projectId,
    bool clearProject = false,
    String? title,
    String? notes,
    TaskPriority? priority,
    TaskStatus? status,
    String? dueDate,
    bool clearDueDate = false,
    bool clearDueAt = false,
    DateTime? startsAt,
    DateTime? endsAt,
    bool clearInterval = false,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    TaskChecklist? checklist,
    TaskAttributes? attributes,
  }) => Task(
    id: id,
    repeat: clearRepeat ? null : repeat ?? this.repeat,
    revision: revision ?? this.revision,
    courseId: courseId,
    projectId: clearProject ? null : projectId ?? this.projectId,
    title: title ?? this.title,
    mode: mode,
    notes: notes ?? this.notes,
    priority: priority ?? this.priority,
    status: status ?? this.status,
    completedAt:
        clearCompletedAt || (status ?? this.status) != TaskStatus.completed
        ? null
        : completedAt ?? this.completedAt,
    dueDate: clearDueDate ? null : dueDate ?? this.dueDate,
    dueAt: clearDueAt ? null : dueAt,
    startsAt: clearInterval ? null : startsAt ?? this.startsAt,
    endsAt: clearInterval ? null : endsAt ?? this.endsAt,
    checklist: checklist ?? this.checklist,
    attributes: attributes ?? this.attributes,
  );
}
