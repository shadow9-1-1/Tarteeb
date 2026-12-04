import '../../shared/dashboard/domain/dashboard.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/tasks/domain/task_mode.dart';

enum AssignmentSort {
  dueDate('Due date'),
  course('Course');

  const AssignmentSort(this.label);
  final String label;
  static AssignmentSort parse(String? value) =>
      value == 'course' ? course : dueDate;
  String get location => '/campus/assignments?sort=$name';
}

/// Calendar dates remain all-day deadlines in the account's time zone. Timed
/// deadlines on the same day come first; legacy undated assignments come last.
int compareAssignmentDeadlines(TaskDocument a, TaskDocument b, String zone) {
  String? day(TaskDocument task) =>
      task.dueDate ??
      (task.dueAt == null
          ? null
          : DashboardCalculator.dateKey(
              DashboardCalculator.local(task.dueAt!, zone),
            ));
  final left = day(a), right = day(b);
  if (left == null && right != null) return 1;
  if (left != null && right == null) return -1;
  final order = left == null ? 0 : left.compareTo(right!);
  if (order != 0 || left == null) return order;
  return a.dueAt == null
      ? (b.dueAt == null ? 0 : 1)
      : b.dueAt == null
      ? -1
      : a.dueAt!.compareTo(b.dueAt!);
}

class AssignmentEntry {
  const AssignmentEntry(this.task, this.course);
  final TaskDocument task;
  final CourseDocument? course;
  String get courseLabel => course == null
      ? 'Unavailable course (${task.courseId})'
      : '${course!.code} · ${course!.title} (${course!.term})${course!.archived ? ' · Archived' : ''}';
}

class AssignmentList {
  AssignmentList(Iterable<AssignmentEntry> entries, this.timeZone)
    : entries = List.unmodifiable(entries);
  final List<AssignmentEntry> entries;
  final String timeZone;
}

abstract final class AssignmentOrder {
  static AssignmentList compute(
    PlanningRecords records,
    AssignmentSort sort, {
    String? timeZone,
  }) {
    final zone = timeZone ?? records.timeZone;
    final courses = {for (final c in records.courses) c.metadata.id: c};
    final entries = records.tasks
        .where(
          (t) => t.mode == TaskMode.campus && !t.archived && t.courseId != null,
        )
        .map((t) => AssignmentEntry(t, courses[t.courseId]))
        .toList();
    int byCourse(AssignmentEntry a, AssignmentEntry b) {
      final left = a.course, right = b.course;
      if (left == null && right != null) return 1;
      if (left != null && right == null) return -1;
      if (left != null && right != null) {
        for (final pair in [
          (left.code, right.code),
          (left.term, right.term),
          (left.title, right.title),
        ]) {
          final order = pair.$1.toLowerCase().compareTo(pair.$2.toLowerCase());
          if (order != 0) return order;
        }
      }
      // Identical course labels still represent different stable course IDs.
      return a.task.courseId!.compareTo(b.task.courseId!);
    }

    entries.sort((a, b) {
      final due = compareAssignmentDeadlines(a.task, b.task, zone);
      final course = byCourse(a, b);
      final primary = sort == AssignmentSort.dueDate ? due : course;
      final secondary = sort == AssignmentSort.dueDate ? course : due;
      if (primary != 0) return primary;
      if (secondary != 0) return secondary;
      return a.task.metadata.id.compareTo(b.task.metadata.id);
    });
    return AssignmentList(entries, zone);
  }
}
