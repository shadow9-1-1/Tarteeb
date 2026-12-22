import '../../../../core/domain/field_validation.dart';
import '../domain/task.dart';

enum TaskEditorField {
  title,
  dueDate,
  startDate,
  startTime,
  endDate,
  endTime,
  notes,
  category,
  tags,
  estimatedMinutes,
  checklist,
}

class TaskValidationState {
  TaskValidationState(Map<TaskEditorField, String> errors, this.interval)
    : errors = Map.unmodifiable(errors);
  final Map<TaskEditorField, String> errors;
  final IntervalValidation interval;
  bool get isValid => errors.isEmpty;
  TaskEditorField? get firstInvalid => errors.keys.firstOrNull;
}

/// Deterministic form validation: does not write, change modes or normalize
/// invalid dates into different dates. The UI owns focus and interaction state.
class TaskEditorViewModel {
  const TaskEditorViewModel();

  TaskValidationState validate({
    required String title,
    required String notes,
    required String dueDate,
    bool repeating = false,
    required Map<IntervalField, String> schedule,
    Task? original,
    List<ChecklistItem> checklist = const [],
    String category = '',
    List<String> tags = const [],
    String estimatedMinutes = '',
  }) {
    final previous = intervalInputFor(original?.startsAt, original?.endsAt);
    final unchanged =
        original != null &&
        IntervalField.values.every(
          (field) => (schedule[field] ?? '').trim() == previous[field],
        );
    // Preserve exact existing instants (seconds and repeated DST times) when
    // the displayed interval was not edited.
    final existingError = unchanged
        ? validateTimeInterval(original.startsAt, original.endsAt)
        : null;
    final interval = unchanged
        ? IntervalValidation(
            {IntervalField.endTime: ?existingError},
            start: original.startsAt,
            end: original.endsAt,
          )
        : validateIntervalInput(schedule);
    final candidates = <TaskEditorField, String?>{
      TaskEditorField.title: validateTaskTitle(title),
      TaskEditorField.dueDate: repeating && dueDate.trim().isEmpty
          ? 'Enter a due date.'
          : validateTaskDueDate(dueDate.trim()),
      for (final field in IntervalField.values)
        TaskEditorField.values.byName(field.name): interval.errors[field],
      TaskEditorField.category: validateTaskCategory(category),
      TaskEditorField.tags: validateTaskTags(tags),
      TaskEditorField.estimatedMinutes: validateEstimatedMinutes(
        estimatedMinutes,
      ),
      TaskEditorField.notes: validateTaskNotes(notes),
      TaskEditorField.checklist: TaskChecklist.validateItems(checklist),
    };
    return TaskValidationState({
      for (final entry in candidates.entries)
        if (entry.value != null) entry.key: entry.value!,
    }, interval);
  }
}
