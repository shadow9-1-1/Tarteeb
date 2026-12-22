import 'package:timezone/timezone.dart' as tz;

import '../../shared/calendar/domain/calendar.dart';
import '../../shared/calendar/domain/schedule_conflict.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';

/// Only actual intervals reserve time. Deadlines can coexist with a task's
/// schedule, and a reminder alone has no duration.
class PersonalSchedule {
  PersonalSchedule.fromRecords(PlanningRecords records)
    : this(
        records.tasks.where((t) => !t.archived).map((t) => t.toDomain()),
        blocks: records.calendar,
        habits: records.habits,
      );

  PersonalSchedule(
    Iterable<Task> tasks, {
    Iterable<CalendarDocument> blocks = const [],
    Iterable<HabitDocument> habits = const [],
  }) {
    final open = <String>{};
    for (final task in tasks) {
      if (task.mode != TaskMode.personal || task.isCompleted) continue;
      open.add(task.id);
      if (task.startsAt == null || task.endsAt == null) continue;
      final entry = CalendarEntry(
        id: task.id,
        kind: CalendarEntryKind.task,
        title: task.title,
        at: task.startsAt,
        until: task.endsAt,
      );
      _entries[entry.identity] = entry;
    }
    final activeHabits = {
      for (final habit in habits)
        if (habit.mode == TaskMode.personal && !habit.archived)
          habit.metadata.id,
    };
    for (final block in blocks) {
      if (block.mode != TaskMode.personal || block.archived) continue;
      CalendarEntryKind? source;
      switch (block.sourceType) {
        case CalendarSource.task:
          if (!open.contains(block.sourceId)) continue;
          source = CalendarEntryKind.task;
        case CalendarSource.habit:
          if (!activeHabits.contains(block.sourceId)) continue;
          source = CalendarEntryKind.habit;
        case CalendarSource.course || CalendarSource.meeting:
          continue;
        case null:
          break;
      }
      final entry = CalendarEntry(
        id: block.metadata.id,
        kind: CalendarEntryKind.calendar,
        title: block.title,
        at: block.startsAt,
        until: block.endsAt,
        sourceKind: source,
        sourceId: block.sourceId,
      );
      // The calendar replaces a generated occurrence with its explicit block.
      _entries[entry.identity] = entry;
    }
  }

  final _entries = <String, CalendarEntry>{};

  List<ScheduleConflict> forDraft(CalendarEntry draft) =>
      ScheduleConflict.forDraft(draft, _entries.values);

  Iterable<CalendarEntry> occupied(DateTime start, DateTime end) => _entries
      .values
      .where((e) => e.at!.isBefore(end) && e.until!.isAfter(start));

  List<ScheduleConflict> between(DateTime start, DateTime end) =>
      ScheduleConflict.detect(occupied(start, end));

  List<ScheduleConflict> forPeriod(CalendarSelection selection, String zone) {
    final location = CalendarCalculator.local(selection.date, zone).location;
    DateTime boundary(DateTime d) =>
        tz.TZDateTime(location, d.year, d.month, d.day);
    return between(boundary(selection.start), boundary(selection.end));
  }
}
