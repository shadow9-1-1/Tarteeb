import '../../shared/planning/domain/planning_records.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';

/// All-time totals for one course. PlanningRecords enforces unique, same-owner
/// document IDs. A course-linked run can also contribute to one plan.
class CourseMetrics {
  CourseMetrics._(
    this.studySeconds,
    this.focusRuns,
    this.completed,
    this.total,
    this._planSeconds,
  );

  final int studySeconds, focusRuns, completed, total;
  final Map<String, int> _planSeconds;
  int get studyMinutes => studySeconds ~/ 60;
  int get remaining => total - completed;
  double? get completion => total == 0 ? null : completed / total;
  int secondsForPlan(String id) => _planSeconds[id] ?? 0;

  factory CourseMetrics.calculate(PlanningRecords records, String courseId) {
    final taskIds = <String>{};
    var completed = 0;
    for (final task in records.tasks) {
      if (task.archived ||
          task.mode != TaskMode.campus ||
          task.courseId != courseId) {
        continue;
      }
      taskIds.add(task.metadata.id);
      if (task.status == TaskStatus.completed) completed++;
    }

    var seconds = 0, runs = 0;
    final plans = <String, int>{};
    for (final run in records.focus) {
      if (run.archived || run.mode != TaskMode.campus) continue;
      if (run.courseId != courseId && !taskIds.contains(run.taskId)) continue;
      seconds += run.durationSeconds;
      runs++;
      final plan = run.studySessionId;
      if (plan != null) {
        plans[plan] = (plans[plan] ?? 0) + run.durationSeconds;
      }
    }
    return CourseMetrics._(seconds, runs, completed, taskIds.length, plans);
  }
}
