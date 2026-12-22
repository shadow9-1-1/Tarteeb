import 'package:timezone/timezone.dart' as tz;

import '../../planning/domain/planning_document.dart';
import '../../planning/domain/planning_records.dart';
import '../../settings/domain/profile_preferences.dart';
import '../../tasks/domain/task.dart';
import '../../tasks/domain/task_deadline.dart';
import '../../tasks/domain/task_mode.dart';

enum CalendarView { day, week, month }

/// UTC is only a container for calendar components here, never a due instant.
DateTime calendarDate(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);

class CalendarSelection {
  CalendarSelection(DateTime date, {this.view = CalendarView.month})
    : date = calendarDate(date) {
    if (date.year < 1 || date.year > 9999) {
      throw ArgumentError('Choose a date between years 0001 and 9999.');
    }
  }
  final DateTime date;
  final CalendarView view;
  DateTime get start => switch (view) {
    CalendarView.day => date,
    CalendarView.week => date.subtract(Duration(days: date.weekday - 1)),
    CalendarView.month => DateTime.utc(date.year, date.month),
  };
  DateTime get end => switch (view) {
    CalendarView.day => start.add(const Duration(days: 1)),
    CalendarView.week => start.add(const Duration(days: 7)),
    CalendarView.month => DateTime.utc(date.year, date.month + 1),
  };
  CalendarSelection? move(int direction) {
    if (direction != -1 && direction != 1) {
      throw ArgumentError('Invalid direction.');
    }
    final target = view == CalendarView.month
        ? DateTime.utc(date.year, date.month + direction)
        : date.add(
            Duration(days: direction * (view == CalendarView.week ? 7 : 1)),
          );
    if (target.year < 1 || target.year > 9999) return null;
    final day = view == CalendarView.month
        ? DateTime.utc(
            target.year,
            target.month,
            date.day.clamp(
              1,
              DateTime.utc(target.year, target.month + 1, 0).day,
            ),
          )
        : target;
    return CalendarSelection(day, view: view);
  }
}

enum CalendarEntryKind { task, meeting, habit, calendar }

class CalendarEntry {
  const CalendarEntry({
    required this.id,
    required this.kind,
    required this.title,
    this.at,
    this.until,
    this.date,
    this.detail = '',
    this.sourceKind,
    this.sourceId,
    this.occurrenceDate,
  });
  final String id, title, detail;
  final CalendarEntryKind kind;
  final DateTime? at, until;
  final String? date;
  final CalendarEntryKind? sourceKind;
  final String? sourceId;
  final String? occurrenceDate;
  bool get allDay => date != null;
  String get identity =>
      '${(sourceKind ?? kind).name}/${sourceKind == null ? id : sourceId}/${date ?? at!.toUtc().microsecondsSinceEpoch}';
}

class CalendarDay {
  CalendarDay(this.date, List<CalendarEntry> entries)
    : entries = List.unmodifiable(entries);
  final DateTime date;
  final List<CalendarEntry> entries;
  String get key => TaskDeadline.dateKey(date);
}

class CalendarPage {
  CalendarPage({
    required this.mode,
    required this.selection,
    required this.timeZone,
    required List<CalendarDay> days,
  }) : days = List.unmodifiable(days);
  final CalendarSelection selection;
  final TaskMode mode;
  final String timeZone;
  final List<CalendarDay> days;
  bool get isEmpty => days.every((day) => day.entries.isEmpty);
}

abstract final class CalendarCalculator {
  static tz.TZDateTime local(DateTime instant, String zone) {
    if (!ProfilePreferences.validTimeZone(zone)) {
      throw const FormatException('Invalid calendar time zone.');
    }
    return tz.TZDateTime.from(instant.toUtc(), tz.getLocation(zone));
  }

  /// All three views use the same projection and half-open interval boundaries.
  /// Past open deadlines remain visible; there is no implicit "now" cutoff.
  static CalendarPage compute(
    PlanningRecords records,
    TaskMode mode,
    CalendarSelection selection, {
    String? timeZone,
  }) {
    final zoneName = timeZone ?? records.timeZone;
    final zone = local(selection.date, zoneName).location;
    DateTime boundary(DateTime day) =>
        tz.TZDateTime(zone, day.year, day.month, day.day);
    final start = boundary(selection.start), end = boundary(selection.end);
    final entries = <CalendarEntry>[];
    bool overlaps(DateTime at, DateTime? until) =>
        at.isBefore(end) &&
        (until == null ? !at.isBefore(start) : until.isAfter(start));
    final tasks = records.tasks
        .where(
          (t) =>
              t.mode == mode &&
              !t.archived &&
              (t.repeat != null || t.status != TaskStatus.completed),
        )
        .toList();
    final courses = records.courses
        .where((c) => c.mode == mode && !c.archived)
        .map((c) => c.metadata.id)
        .toSet();
    final meetings = records.meetings
        .where(
          (m) => m.mode == mode && !m.archived && courses.contains(m.courseId),
        )
        .toList();
    final habits = records.habits
        .where((h) => h.mode == mode && !h.archived)
        .toList();
    for (final task in tasks) {
      if (task.repeat case final rule?) {
        for (final date in rule.schedule.between(
          selection.start,
          selection.end,
        )) {
          if (rule.completed.contains(date) ||
              TaskDeadline.dateKey(boundary(LocalRepeat.parse(date))) != date) {
            continue;
          }
          entries.add(
            CalendarEntry(
              id: task.metadata.id,
              kind: CalendarEntryKind.task,
              title: task.title,
              date: date,
              occurrenceDate: date,
              detail: '${rule.frequency.label} deadline',
            ),
          );
        }
      } else if (task.dueDate != null) {
        final date = task.dueDate!;
        final day = calendarDate(DateTime.parse(date));
        if (!day.isBefore(selection.start) && day.isBefore(selection.end)) {
          entries.add(
            CalendarEntry(
              id: task.metadata.id,
              kind: CalendarEntryKind.task,
              title: task.title,
              date: date,
              detail: 'Task deadline',
            ),
          );
        }
      } else {
        final at = task.dueAt ?? task.startsAt;
        final until = task.dueAt == null ? task.endsAt : null;
        if (at != null && overlaps(at, until)) {
          entries.add(
            CalendarEntry(
              id: task.metadata.id,
              kind: CalendarEntryKind.task,
              title: task.title,
              at: at,
              until: until,
              detail: task.dueAt == null ? 'Scheduled task' : 'Task deadline',
            ),
          );
        }
      }
    }
    for (final meeting in meetings) {
      entries.addAll(meetingOccurrences(meeting, start, end));
    }
    for (final habit in habits) {
      if (habit.reminderMinute == null) continue;
      for (final date in _dates(start, end, habit.timeZone)) {
        if (!habit.schedule.includes(TaskDeadline.dateKey(date))) continue;
        final at = wallTime(date, habit.reminderMinute!);
        if (at != null && overlaps(at, null)) {
          entries.add(
            CalendarEntry(
              id: habit.metadata.id,
              kind: CalendarEntryKind.habit,
              title: habit.title,
              at: at,
              detail: 'Habit reminder',
              occurrenceDate: TaskDeadline.dateKey(date),
            ),
          );
        }
      }
    }
    for (final event in records.calendar.where(
      (e) => e.mode == mode && !e.archived,
    )) {
      // Keep linked overrides even outside the range: a shorter explicit block
      // must suppress the same generated occurrence consistently in every view.
      final active = switch (event.sourceType) {
        CalendarSource.task => tasks.any(
          (t) => t.metadata.id == event.sourceId,
        ),
        CalendarSource.course => courses.contains(event.sourceId),
        CalendarSource.meeting => meetings.any(
          (m) => m.metadata.id == event.sourceId,
        ),
        CalendarSource.habit => habits.any(
          (h) => h.metadata.id == event.sourceId,
        ),
        null => true,
      };
      if (!active) continue;
      entries.add(
        CalendarEntry(
          id: event.metadata.id,
          kind: CalendarEntryKind.calendar,
          title: event.title,
          at: event.startsAt,
          until: event.endsAt,
          detail: event.location ?? event.notes,
          sourceKind: switch (event.sourceType) {
            CalendarSource.task => CalendarEntryKind.task,
            CalendarSource.meeting => CalendarEntryKind.meeting,
            CalendarSource.habit => CalendarEntryKind.habit,
            _ => null,
          },
          sourceId: event.sourceId,
        ),
      );
    }
    // An explicit linked block supersedes the identical generated occurrence.
    final unique = <String, CalendarEntry>{
      for (final entry in entries) entry.identity: entry,
    };
    final days = <CalendarDay>[];
    for (
      var day = selection.start;
      day.isBefore(selection.end);
      day = day.add(const Duration(days: 1))
    ) {
      final key = TaskDeadline.dateKey(day);
      final dayStart = boundary(day),
          dayEnd = boundary(day.add(const Duration(days: 1)));
      final onDay = unique.values
          .where(
            (e) => e.date != null
                ? e.date == key
                : e.at!.isBefore(dayEnd) &&
                      (e.until == null
                          ? !e.at!.isBefore(dayStart)
                          : e.until!.isAfter(dayStart)),
          )
          .toList();
      onDay.sort((a, b) {
        if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
        final order = a.allDay ? 0 : a.at!.compareTo(b.at!);
        return order == 0 ? a.identity.compareTo(b.identity) : order;
      });
      days.add(CalendarDay(day, onDay));
    }
    return CalendarPage(
      mode: mode,
      selection: selection,
      timeZone: zoneName,
      days: days,
    );
  }

  /// Project only matching weekdays inside the term and the requested window.
  /// Calendar views and Campus conflict checks share gap and fold handling.
  static Iterable<CalendarEntry> meetingOccurrences(
    MeetingDocument meeting,
    DateTime start,
    DateTime end,
  ) sync* {
    final first = local(start, meeting.timeZone);
    final from = DateTime.parse('${meeting.validFrom}T00:00:00Z');
    final through = DateTime.parse('${meeting.validUntil}T00:00:00Z');
    final last = calendarDate(local(end, meeting.timeZone));
    var day = calendarDate(first);
    if (day.isBefore(from)) day = from;
    day = day.add(Duration(days: (meeting.weekday - day.weekday) % 7));
    for (
      ;
      !day.isAfter(through) && !day.isAfter(last);
      day = day.add(const Duration(days: 7))
    ) {
      final date = tz.TZDateTime(first.location, day.year, day.month, day.day);
      if (calendarDate(date) != day) continue;
      final at = wallTime(date, meeting.startMinute);
      final until = wallTime(date, meeting.endMinute);
      if (at == null ||
          until == null ||
          !until.isAfter(at) ||
          !at.isBefore(end) ||
          !until.isAfter(start)) {
        continue;
      }
      yield CalendarEntry(
        id: meeting.metadata.id,
        kind: CalendarEntryKind.meeting,
        title: meeting.title,
        at: at,
        until: until,
        detail: meeting.room,
        occurrenceDate: TaskDeadline.dateKey(day),
      );
    }
  }

  static Iterable<tz.TZDateTime> _dates(
    DateTime start,
    DateTime end,
    String zone,
  ) sync* {
    final first = local(start, zone), last = local(end, zone);
    for (
      var day = calendarDate(first);
      !day.isAfter(calendarDate(last));
      day = day.add(const Duration(days: 1))
    ) {
      final wall = tz.TZDateTime(first.location, day.year, day.month, day.day);
      if (calendarDate(wall) == day) yield wall;
    }
  }

  static tz.TZDateTime? wallTime(tz.TZDateTime date, int minute) {
    final target = calendarDate(date).add(Duration(minutes: minute));
    final value = tz.TZDateTime(
      date.location,
      target.year,
      target.month,
      target.day,
      target.hour,
      target.minute,
    );
    // Skip nonexistent recurrence times during a DST gap. Fold choice is stable.
    return value.year == target.year &&
            value.month == target.month &&
            value.day == target.day &&
            value.hour == target.hour &&
            value.minute == target.minute
        ? value
        : null;
  }
}
