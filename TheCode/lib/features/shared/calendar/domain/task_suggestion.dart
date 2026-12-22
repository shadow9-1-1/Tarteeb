import '../../planning/domain/planning_document.dart';
import '../../planning/domain/planning_records.dart';
import '../../tasks/domain/task.dart';
import '../../tasks/domain/task_deadline.dart';
import '../../tasks/domain/task_mode.dart';
import '../../tasks/domain/task_order.dart';
import 'calendar.dart';
import 'free_intervals.dart';

/// A single alternative for a selected gap. Other tasks never move to make room.
final class TaskSuggestion {
  const TaskSuggestion._(
    this.ownerId,
    this.zone,
    this.task,
    this.start,
    this.end,
  );

  final String ownerId, zone;
  final Task task;
  final DateTime start, end;
  bool get movesTask => task.startsAt != null;
  bool get usesDefault => !movesTask && task.estimatedMinutes == null;

  static List<TaskSuggestion> forGap(
    PlanningRecords records,
    TaskMode mode,
    TimeInterval gap,
    DateTime now,
  ) {
    // Start at the first whole minute in the gap strictly after now.
    final earliest = gap.start.isAfter(now)
        ? gap.start
        : now.add(const Duration(microseconds: 1));
    const minute = Duration.microsecondsPerMinute;
    final micros = earliest.microsecondsSinceEpoch;
    final start = DateTime.fromMicrosecondsSinceEpoch(
      micros + (-micros % minute),
      isUtc: true,
    );
    if (!start.isBefore(gap.end)) return const [];
    final order = TaskOrder.suggest(
      records.tasks.where((d) => !d.archived).map((d) => d.toDomain()),
      mode: mode,
      now: now,
      timeZone: records.timeZone,
    );
    final result = <TaskSuggestion>[];
    for (final row in order.rows) {
      final task = row.task;
      if (!_eligible(records, task)) continue;
      final duration = task.startsAt == null
          ? Duration(minutes: task.estimatedMinutes ?? 25)
          : task.endsAt!.difference(task.startsAt!);
      final end = start.add(duration);
      if (end.isAfter(gap.end) || end.year > 9999) continue;
      result.add(
        TaskSuggestion._(records.ownerId, records.timeZone, task, start, end),
      );
    }
    return List.unmodifiable(result);
  }

  // An explicit linked calendar block is a separate commitment. A task-only
  // patch cannot move that record or replace it with a second interval.
  static bool _eligible(PlanningRecords records, Task task) =>
      (task.courseId == null ||
          records.courses.any(
            (c) => c.metadata.id == task.courseId && !c.archived,
          )) &&
      !records.calendar.any(
        (e) =>
            !e.archived &&
            e.mode == task.mode &&
            e.sourceType == CalendarSource.task &&
            e.sourceId == task.id,
      );

  /// Also checked inside the write transaction against the actual saved task.
  bool matches(Task current) {
    final active = task.repeat == null ? current : current.onDay(task.dueDate!);
    return active.mode == task.mode &&
        active.id == task.id &&
        active.revision == task.revision &&
        active.title == task.title &&
        active.status == task.status &&
        active.priority == task.priority &&
        active.estimatedMinutes == task.estimatedMinutes &&
        active.courseId == task.courseId &&
        active.dueAt == task.dueAt &&
        active.dueDate == task.dueDate &&
        active.startsAt == task.startsAt &&
        active.endsAt == task.endsAt;
  }

  bool canApply(PlanningRecords latest, BusyEntries busy, DateTime now) {
    if (latest.ownerId != ownerId ||
        latest.timeZone != zone ||
        !start.isAfter(now) ||
        !_eligible(latest, task)) {
      return false;
    }
    final saved = latest.tasks
        .where(
          (d) => d.metadata.id == task.id && d.mode == task.mode && !d.archived,
        )
        .firstOrNull;
    if (saved == null || !matches(saved.toDomain())) return false;
    final today = TaskDeadline.dateKey(CalendarCalculator.local(now, zone));
    if (task.repeat != null && task.repeat!.activeDate(today) != task.dueDate) {
      return false;
    }
    return busy(latest, start, end).isEmpty;
  }

  bool isSaved(PlanningRecords records) =>
      records.ownerId == ownerId &&
      records.tasks.any(
        (d) =>
            d.mode == task.mode &&
            d.metadata.id == task.id &&
            !d.archived &&
            d.startsAt == start &&
            d.endsAt == end,
      );
}
