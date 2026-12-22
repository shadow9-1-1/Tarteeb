import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task_checklist.dart';

/// FR-P09. An empty goal has no measurable progress. Only the displayed
/// percentage is rounded, so the bar and completion state remain exact.
class GoalProgress {
  GoalProgress(TaskChecklist milestones)
    : completed = milestones.completed,
      total = milestones.items.length;

  final int completed, total;

  double? get fraction => total == 0 ? null : completed / total;
  int? get percent => total == 0 ? null : (100 * completed / total).round();
  bool get isComplete => total > 0 && completed == total;

  String get label => total == 0
      ? 'No milestones yet'
      : '$completed of $total ${total == 1 ? 'milestone' : 'milestones'} complete';
}

extension PersonalGoal on GoalDocument {
  GoalProgress get progress => GoalProgress(milestones);
  bool get isComplete => progress.isComplete;
  String get milestoneLabel => progress.label;

  /// Date-only ISO keys sort by calendar day, even across DST changes.
  String targetLabel(String? today) {
    if (isComplete) return 'Completed · Target $targetDate';
    if (targetDate == today) return 'Due today · $targetDate';
    if (today != null && targetDate.compareTo(today) < 0) {
      return 'Overdue · $targetDate';
    }
    return 'Target $targetDate';
  }

  GoalDocument setCompleted(String id, bool completed) {
    if (!milestones.items.any((item) => item.id == id)) {
      throw const FormatException('Unknown milestone.');
    }
    return GoalDocument(
      metadata: metadata,
      title: title,
      description: description,
      targetDate: targetDate,
      archived: archived,
      milestones: TaskChecklist([
        for (final item in milestones.items)
          item.id == id ? item.copyWith(isCompleted: completed) : item,
      ]),
    );
  }

  bool matches(GoalDocument other) =>
      metadata.ownerId == other.metadata.ownerId &&
      metadata.id == other.metadata.id &&
      title == other.title &&
      description == other.description &&
      targetDate == other.targetDate &&
      archived == other.archived &&
      milestones.sameItems(other.milestones.items);
}

int compareGoals(GoalDocument a, GoalDocument b) {
  if (a.isComplete != b.isComplete) return a.isComplete ? 1 : -1;
  final date = a.targetDate.compareTo(b.targetDate);
  if (date != 0) return date;
  final title = a.title.compareTo(b.title);
  return title == 0 ? a.metadata.id.compareTo(b.metadata.id) : title;
}
