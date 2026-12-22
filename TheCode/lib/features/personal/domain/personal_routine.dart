import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task_checklist.dart';

extension PersonalRoutine on RoutineDocument {
  /// Never write a reset on read. The first action of a new day starts clean.
  TaskChecklist stepsOn(String today) =>
      progressDate == today ? steps : _unchecked();

  TaskChecklist _unchecked() => TaskChecklist(
    steps.items.map((item) => item.copyWith(isCompleted: false)),
  );

  RoutineDocument restart(String today) => _withProgress(today, _unchecked());

  RoutineDocument setStep(String today, String id, bool completed) {
    final current = stepsOn(today);
    if (!current.items.any((item) => item.id == id)) {
      throw const FormatException('Unknown routine step.');
    }
    return _withProgress(
      today,
      TaskChecklist([
        for (final item in current.items)
          item.id == id ? item.copyWith(isCompleted: completed) : item,
      ]),
    );
  }

  RoutineDocument _withProgress(String today, TaskChecklist updated) =>
      RoutineDocument(
        metadata: metadata,
        title: title,
        type: type,
        steps: updated,
        progressDate: today,
        archived: archived,
      );

  bool matches(RoutineDocument other) =>
      metadata.ownerId == other.metadata.ownerId &&
      metadata.id == other.metadata.id &&
      title == other.title &&
      type == other.type &&
      progressDate == other.progressDate &&
      archived == other.archived &&
      steps.sameItems(other.steps.items);
}

int compareRoutines(RoutineDocument a, RoutineDocument b) {
  final type = a.type.index.compareTo(b.type.index);
  if (type != 0) return type;
  final title = a.title.toLowerCase().compareTo(b.title.toLowerCase());
  return title == 0 ? a.metadata.id.compareTo(b.metadata.id) : title;
}
