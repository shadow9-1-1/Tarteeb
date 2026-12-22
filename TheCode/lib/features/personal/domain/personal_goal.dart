import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task_checklist.dart';

extension PersonalGoal on GoalDocument {
  bool get isComplete =>
      milestones.items.isNotEmpty &&
      milestones.completed == milestones.items.length;

  String get milestoneLabel => milestones.items.isEmpty
      ? 'No milestones yet'
      : '${milestones.completed} of ${milestones.items.length} ${milestones.items.length == 1 ? 'milestone' : 'milestones'} complete';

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
