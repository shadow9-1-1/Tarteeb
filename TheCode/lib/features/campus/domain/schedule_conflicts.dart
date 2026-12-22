import 'package:timezone/timezone.dart' as tz;

import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_deadline.dart';
import '../../shared/tasks/domain/task_mode.dart';

class ScheduleConflict {
  const ScheduleConflict(this.first, this.second);
  final CalendarEntry first, second;
  DateTime get start => first.at!.isAfter(second.at!) ? first.at! : second.at!;
  DateTime get end =>
      first.until!.isBefore(second.until!) ? first.until! : second.until!;

  static int compare(ScheduleConflict a, ScheduleConflict b) {
    final time = a.start.compareTo(b.start);
    if (time != 0) return time;
    final first = a.first.identity.compareTo(b.first.identity);
    return first != 0 ? first : a.second.identity.compareTo(b.second.identity);
  }
}

/// Only active, timed Campus records occupy the schedule. Explicit blocks
/// replace matching occurrences by source kind, ID and exact start instant.
class CampusSchedule {
  final _fixed = <String, CalendarEntry>{};
  final _meetings = <String, MeetingDocument>{};
  final _courses = <String, CourseDocument>{};

  CampusSchedule(PlanningRecords records) {
    for (final course in records.courses) {
      if (!course.archived) _courses[course.metadata.id] = course;
    }
    for (final m in records.meetings) {
      if (!m.archived && _courses.containsKey(m.courseId)) {
        _meetings[m.metadata.id] = m;
      }
    }
    final tasks = <String, TaskDocument>{};
    for (final t in records.tasks) {
      if (t.mode != TaskMode.campus ||
          t.archived ||
          t.status == TaskStatus.completed ||
          (t.courseId != null && !_courses.containsKey(t.courseId))) {
        continue;
      }
      tasks[t.metadata.id] = t;
      // A deadline can coexist with scheduled work. Only the interval blocks time.
      if (t.startsAt == null || t.endsAt == null) continue;
      final entry = CalendarEntry(
        id: t.metadata.id,
        kind: CalendarEntryKind.task,
        title: _label(t.title, t.courseId),
        at: t.startsAt,
        until: t.endsAt,
      );
      _fixed[entry.identity] = entry;
    }
    for (final e in records.calendar) {
      if (e.archived || e.mode != TaskMode.campus) continue;
      final source = e.sourceId;
      String? courseId;
      CalendarEntryKind? sourceKind;
      switch (e.sourceType) {
        case CalendarSource.course:
          if (!_courses.containsKey(source)) continue;
          courseId = source;
        case CalendarSource.meeting:
          final meeting = _meetings[source];
          if (meeting == null || !inTerm(e, meeting)) continue;
          courseId = meeting.courseId;
          sourceKind = CalendarEntryKind.meeting;
        case CalendarSource.task:
          final task = tasks[source];
          if (task == null) continue;
          courseId = task.courseId;
          sourceKind = CalendarEntryKind.task;
        case CalendarSource.habit:
          continue;
        case null:
          break;
      }
      final entry = CalendarEntry(
        id: e.metadata.id,
        kind: CalendarEntryKind.calendar,
        title: _label(e.title, courseId),
        at: e.startsAt,
        until: e.endsAt,
        sourceKind: sourceKind,
        sourceId: source,
      );
      _fixed[entry.identity] = entry;
    }
  }

  static bool inTerm(CalendarDocument event, MeetingDocument meeting) {
    final date = TaskDeadline.dateKey(
      CalendarCalculator.local(event.startsAt, meeting.timeZone),
    );
    return date.compareTo(meeting.validFrom) >= 0 &&
        date.compareTo(meeting.validUntil) <= 0;
  }

  String _label(String title, String? courseId) {
    final course = _courses[courseId];
    if (course == null) return title;
    final name = title.startsWith('${course.code} · ')
        ? title
        : '${course.code} · $title';
    return '$name · ${course.term}';
  }

  Iterable<CalendarEntry> _occurrences(
    MeetingDocument m,
    DateTime start,
    DateTime end,
  ) sync* {
    for (final entry in CalendarCalculator.meetingOccurrences(m, start, end)) {
      if (_fixed.containsKey(entry.identity)) continue;
      yield CalendarEntry(
        id: entry.id,
        kind: entry.kind,
        title: _label(m.title, m.courseId),
        at: entry.at,
        until: entry.until,
      );
    }
  }

  Iterable<CalendarEntry> _between(DateTime start, DateTime end) sync* {
    for (final entry in _fixed.values) {
      if (entry.at!.isBefore(end) && entry.until!.isAfter(start)) yield entry;
    }
    for (final m in _meetings.values) {
      yield* _occurrences(m, start, end);
    }
  }

  List<ScheduleConflict> forWeek(CalendarSelection week, String zone) {
    final location = tz.getLocation(zone);
    DateTime boundary(DateTime d) =>
        tz.TZDateTime(location, d.year, d.month, d.day);
    final entries = _between(boundary(week.start), boundary(week.end)).toList()
      ..sort((a, b) {
        final order = a.at!.compareTo(b.at!);
        return order != 0 ? order : a.identity.compareTo(b.identity);
      });
    final conflicts = <ScheduleConflict>[];
    final active = <CalendarEntry>[];
    for (final next in entries) {
      active.removeWhere((e) => !e.until!.isAfter(next.at!));
      for (final prior in active) {
        conflicts.add(ScheduleConflict(prior, next));
      }
      active.add(next);
    }
    return List.unmodifiable(conflicts);
  }

  List<ScheduleConflict> forInterval(CalendarEntry draft) {
    final result = <ScheduleConflict>[];
    for (final entry in _between(draft.at!, draft.until!)) {
      if (entry.kind == draft.kind && entry.id == draft.id) continue;
      if (entry.identity == draft.identity) continue;
      result.add(ScheduleConflict(draft, entry));
    }
    return result..sort(ScheduleConflict.compare);
  }

  /// Show the first overlap with each saved source, even late in the term.
  /// The timetable shows each actual weekly occurrence after saving.
  List<ScheduleConflict> forMeeting(MeetingDocument draft) {
    final result = <ScheduleConflict>[];
    for (final entry in _fixed.values) {
      if (entry.sourceKind == CalendarEntryKind.meeting &&
          entry.sourceId == draft.metadata.id) {
        continue;
      }
      final match = _occurrences(draft, entry.at!, entry.until!).firstOrNull;
      if (match != null) result.add(ScheduleConflict(match, entry));
    }
    for (final other in _meetings.values) {
      if (other.metadata.id == draft.metadata.id) continue;
      if (other.timeZone == draft.timeZone &&
          (other.weekday != draft.weekday ||
              other.startMinute >= draft.endMinute ||
              draft.startMinute >= other.endMinute)) {
        continue;
      }
      // Pad civil dates for zones either side of UTC. Each generator still
      // enforces its own inclusive term and resolves DST in its local zone.
      final from = [draft.validFrom, other.validFrom]..sort();
      final until = [draft.validUntil, other.validUntil]..sort();
      final start = DateTime.parse('${from.last}T00:00:00Z')
          .subtract(const Duration(days: 1));
      final end = DateTime.parse('${until.first}T00:00:00Z')
          .add(const Duration(days: 2));
      if (!start.isBefore(end)) continue;
      final a = _occurrences(draft, start, end).iterator;
      final b = _occurrences(other, start, end).iterator;
      if (!a.moveNext() || !b.moveNext()) continue;
      while (true) {
        if (!a.current.until!.isAfter(b.current.at!)) {
          if (!a.moveNext()) break;
        } else if (!b.current.until!.isAfter(a.current.at!)) {
          if (!b.moveNext()) break;
        } else {
          result.add(ScheduleConflict(a.current, b.current));
          break;
        }
      }
    }
    return result..sort(ScheduleConflict.compare);
  }
}
