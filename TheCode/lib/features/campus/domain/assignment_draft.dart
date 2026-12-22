import '../../../core/domain/field_validation.dart';
import '../../../core/domain/repository_failure.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';

/// Assignments are Campus tasks with a required stable course link and deadline.
class AssignmentDraft {
  const AssignmentDraft({
    required this.title,
    required this.dueDate,
    this.notes = '',
    this.subtasks = const TaskChecklist.empty(),
    this.status = TaskStatus.toDo,
    this.priority = TaskPriority.normal,
  });
  final String title, dueDate, notes;
  final TaskStatus status;
  final TaskPriority priority;
  final TaskChecklist subtasks;

  TaskDocument document(DocumentMetadata metadata, CourseDocument course) {
    if (metadata.ownerId != course.metadata.ownerId) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    if (course.archived) throw const RepositoryFailure(FailureKind.conflict);
    if (validateTaskTitle(title) != null ||
        validateTaskNotes(notes) != null ||
        validateDate(dueDate.trim(), required: true) != null) {
      throw const RepositoryFailure(FailureKind.invalidData);
    }
    return TaskDocument(
      metadata: metadata,
      mode: TaskMode.campus,
      title: title.trim(),
      notes: notes.trim(),
      dueDate: dueDate.trim(),
      status: status,
      priority: priority,
      courseId: course.metadata.id,
      checklist: subtasks,
    );
  }
}

/// Reconcile an uncertain create without replaying it or allocating another ID.
bool sameAssignment(TaskDocument saved, TaskDocument submitted) =>
    saved.metadata.id == submitted.metadata.id &&
    saved.metadata.ownerId == submitted.metadata.ownerId &&
    saved.mode == TaskMode.campus &&
    !saved.archived &&
    saved.courseId == submitted.courseId &&
    saved.checklist.sameItems(submitted.checklist.items) &&
    saved.title == submitted.title &&
    saved.notes == submitted.notes &&
    saved.dueDate == submitted.dueDate &&
    saved.status == submitted.status &&
    saved.priority == submitted.priority;
