import 'package:timezone/timezone.dart' as tz;

import '../../settings/domain/profile_preferences.dart';
import 'task.dart';
import 'task_deadline.dart';
import 'task_mode.dart';

/// Ranked from first to last in both workspaces.
enum TaskUrgency { overdue, today, later, undated }

/// A single pending occurrence with its deadline in the owner's calendar.
class RankedTask {
  const RankedTask._(this.task, this.urgency, this.day, this.localDeadline);

  final Task task;
  final TaskUrgency urgency;
  final String? day;
  final DateTime? localDeadline;

  // Ranking is independent of the display order of the editor's chips.
  static int _priority(TaskPriority value) => switch (value) {
    TaskPriority.high => 0,
    TaskPriority.normal => 1,
    TaskPriority.low => 2,
  };

  // Untimed deadlines stay open through the local day. The final ID key
  // makes the result independent of repository order and sort stability.
  static int _compare(RankedTask a, RankedTask b) {
    final group = a.urgency.index.compareTo(b.urgency.index);
    if (group != 0) return group;
    final priority = _priority(a.task.priority)
        .compareTo(_priority(b.task.priority));
    if (priority != 0) return priority;
    final date = (a.day ?? '').compareTo(b.day ?? '');
    if (date != 0) return date;
    final time = _knownFirst(a.task.dueAt, b.task.dueAt);
    if (time != 0) return time;
    final effort = _knownFirst(
      a.task.estimatedMinutes,
      b.task.estimatedMinutes,
    );
    return effort != 0 ? effort : a.task.id.compareTo(b.task.id);
  }

  static int _knownFirst<T extends Comparable<T>>(T? a, T? b) {
    if (a == null) return b == null ? 0 : 1;
    return b == null ? -1 : a.compareTo(b);
  }
}

/// FR-I03. A read-only order over one owner's validated, active task snapshot.
/// Compare urgency, priority, local date, exact instant, estimated minutes,
/// then unique ID. Missing dates and estimates follow known values.
/// No clock reads, schedule changes or input-list mutations.
class TaskOrder {
  TaskOrder._(this.today, this.timeZone, List<RankedTask> rows)
    : rows = List.unmodifiable(rows);

  final String today, timeZone;
  final List<RankedTask> rows;

  factory TaskOrder.suggest(
    Iterable<Task> tasks, {
    required TaskMode mode,
    required DateTime now,
    required String timeZone,
  }) {
    if (!ProfilePreferences.validTimeZone(timeZone)) {
      throw const FormatException('Invalid time zone.');
    }
    final location = tz.getLocation(timeZone);
    final local = tz.TZDateTime.from(now, location);
    final today = TaskDeadline.dateKey(local);
    final rows = <RankedTask>[];
    for (final source in tasks) {
      if (source.mode != mode) continue;
      final task = source.onDay(today);
      if (task.isCompleted) continue;
      final instant = task.dueAt;
      final deadline = instant == null
          ? null
          : tz.TZDateTime.from(instant, location);
      final day = deadline == null
          ? task.dueDate
          : TaskDeadline.dateKey(deadline);
      final urgency = day == null
          ? TaskUrgency.undated
          : TaskDeadline.isOverdue(task, now: now, today: local)
          ? TaskUrgency.overdue
          : day == today
          ? TaskUrgency.today
          : TaskUrgency.later;
      rows.add(RankedTask._(task, urgency, day, deadline));
    }
    rows.sort(RankedTask._compare);
    return TaskOrder._(today, timeZone, rows);
  }
}
