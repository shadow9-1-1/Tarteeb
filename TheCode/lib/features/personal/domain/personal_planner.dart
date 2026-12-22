import 'package:timezone/timezone.dart' as tz;

import '../../../core/domain/field_validation.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/calendar/domain/schedule_conflict.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import 'personal_schedule.dart';

sealed class PlannerEntry {
  DateTime get start;
  DateTime get end;
  String get key;
}

final class ScheduledTask extends PlannerEntry {
  ScheduledTask(this.task);
  final Task task;
  @override
  DateTime get start => task.startsAt!;
  @override
  DateTime get end => task.endsAt!;
  @override
  String get key => 'task/${task.id}';
}

final class PlannedBlock extends PlannerEntry {
  PlannedBlock(this.block);
  final CalendarDocument block;
  @override
  DateTime get start => block.startsAt;
  @override
  DateTime get end => block.endsAt;
  @override
  String get key => 'block/${block.metadata.id}';
}

class PlannerDay {
  PlannerDay(this.date, Iterable<PlannerEntry> entries, this.conflicts)
    : entries = List.unmodifiable(entries);
  final DateTime date;
  final List<PlannerEntry> entries;
  late final List<Task> tasks = List.unmodifiable(
    entries.whereType<ScheduledTask>().map((e) => e.task),
  );
  final List<ScheduleConflict> conflicts;
  bool overlaps(Task task) => conflicts.any(
    (pair) => [
      pair.first,
      pair.second,
    ].any((e) => e.kind == CalendarEntryKind.task && e.id == task.id),
  );
}

class PersonalPlan {
  PersonalPlan(
    this.selection,
    this.timeZone,
    Iterable<PlannerDay> days,
    Iterable<Task> unplanned,
  ) : days = List.unmodifiable(days),
      unplanned = List.unmodifiable(unplanned);
  final CalendarSelection selection;
  final String timeZone;
  final List<PlannerDay> days;
  final List<Task> unplanned;
  int get blockCount => days
      .expand((d) => d.entries)
      .whereType<PlannedBlock>()
      .map((e) => e.key)
      .toSet()
      .length;
  int get scheduledCount =>
      days.expand((d) => d.tasks).map((t) => t.id).toSet().length;
}

abstract final class PersonalPlanner {
  static PersonalPlan compute(
    Iterable<Task> source,
    CalendarSelection selection,
    String zone, {
    Iterable<CalendarDocument> blocks = const [],
    Iterable<HabitDocument> habits = const [],
  }) {
    if (selection.view == CalendarView.month) {
      throw ArgumentError('Choose day or week.');
    }
    final location = CalendarCalculator.local(selection.date, zone).location;
    final tasks = source.where((t) => t.mode == TaskMode.personal).toList();
    final schedule = PersonalSchedule(tasks, blocks: blocks, habits: habits);
    final planned =
        <PlannerEntry>[
          for (final task in tasks)
            if (task.startsAt != null && task.endsAt != null)
              ScheduledTask(task),
          for (final block in blocks)
            if (block.mode == TaskMode.personal &&
                !block.archived &&
                block.sourceType == null)
              PlannedBlock(block),
        ]..sort((a, b) {
          final order = a.start.compareTo(b.start);
          return order == 0 ? a.key.compareTo(b.key) : order;
        });
    final unplanned =
        tasks
            .where(
              (t) => t.startsAt == null && t.status != TaskStatus.completed,
            )
            .toList()
          ..sort((a, b) {
            final title = a.title.compareTo(b.title);
            return title == 0 ? a.id.compareTo(b.id) : title;
          });
    final days = <PlannerDay>[];
    for (
      var date = selection.start;
      date.isBefore(selection.end);
      date = date.add(const Duration(days: 1))
    ) {
      if (date.year < 1 || date.year > 9999) continue;
      final start = tz.TZDateTime(location, date.year, date.month, date.day);
      final end = tz.TZDateTime(location, date.year, date.month, date.day + 1);
      days.add(
        PlannerDay(
          date,
          planned.where(
            (entry) => entry.start.isBefore(end) && entry.end.isAfter(start),
          ),
          schedule.between(start, end),
        ),
      );
    }
    return PersonalPlan(selection, zone, days, unplanned);
  }

  static Map<IntervalField, String> inputFor(
    DateTime? start,
    DateTime? end,
    String zone,
  ) {
    String part(DateTime? value, bool date) {
      if (value == null) return '';
      final local = CalendarCalculator.local(value, zone).toIso8601String();
      return date ? local.substring(0, 10) : local.substring(11, 16);
    }

    return {
      IntervalField.startDate: part(start, true),
      IntervalField.startTime: part(start, false),
      IntervalField.endDate: part(end, true),
      IntervalField.endTime: part(end, false),
    };
  }

  /// Parse wall-clock inputs in the profile zone, rejecting date rollover/DST gaps.
  /// Repeated fall-back times use the timezone library's deterministic occurrence.
  static IntervalValidation validate(
    Map<IntervalField, String> input,
    String zone,
  ) {
    final errors = <IntervalField, String>{};
    final values = {
      for (final f in IntervalField.values) f: (input[f] ?? '').trim(),
    };
    for (final f in IntervalField.values) {
      final error = f == IntervalField.startDate || f == IntervalField.endDate
          ? validateDate(values[f], required: true)
          : validateTime(values[f], required: true);
      if (error != null) errors[f] = error;
    }
    if (errors.isNotEmpty) return IntervalValidation(errors);
    final location = CalendarCalculator.local(
      DateTime.utc(2000),
      zone,
    ).location;
    DateTime? parse(IntervalField df, IntervalField tf) {
      final day = DateTime.parse('${values[df]}T00:00:00Z');
      final time = values[tf]!.split(':').map(int.parse).toList();
      final result = tz.TZDateTime(
        location,
        day.year,
        day.month,
        day.day,
        time[0],
        time[1],
      );
      if (result.year != day.year ||
          result.month != day.month ||
          result.day != day.day ||
          result.hour != time[0] ||
          result.minute != time[1]) {
        errors[tf] = 'This time does not exist in $zone. Choose another time.';
        return null;
      }
      return result.toUtc();
    }

    final start = parse(IntervalField.startDate, IntervalField.startTime);
    final end = parse(IntervalField.endDate, IntervalField.endTime);
    if (errors.isEmpty) {
      final error = validateTimeInterval(start, end);
      if (error != null) errors[IntervalField.endTime] = error;
    }
    return IntervalValidation(errors, start: start, end: end);
  }
}
