import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/domain/task_order.dart';

enum Quadrant {
  doNow,
  schedule,
  delegate,
  reconsider;

  static Quadrant forTask(RankedTask row) {
    final urgent =
        row.urgency == TaskUrgency.overdue || row.urgency == TaskUrgency.today;
    final important = row.task.priority == TaskPriority.high;
    if (important) return urgent ? doNow : schedule;
    return urgent ? delegate : reconsider;
  }
}

/// A read-only partition of the same current occurrences as Suggested order.
class EisenhowerMatrix {
  EisenhowerMatrix._(this.today, this.timeZone, this.groups);

  factory EisenhowerMatrix.fromOrder(TaskOrder order) {
    final groups = {for (final q in Quadrant.values) q: <RankedTask>[]};
    for (final row in order.rows) {
      if (row.task.mode == TaskMode.personal) {
        groups[Quadrant.forTask(row)]!.add(row);
      }
    }
    return EisenhowerMatrix._(
      order.today,
      order.timeZone,
      Map.unmodifiable({
        for (final q in Quadrant.values)
          q: List<RankedTask>.unmodifiable(groups[q]!),
      }),
    );
  }

  final String today, timeZone;
  final Map<Quadrant, List<RankedTask>> groups;
  List<RankedTask> operator [](Quadrant q) => groups[q]!;
  int get total => groups.values.fold(0, (n, rows) => n + rows.length);
}
