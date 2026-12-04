import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/reminders/domain/reminder.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';

class CampusReminderItem {
  const CampusReminderItem(this.target, this.course);
  final ReminderTarget target;
  final CourseDocument course;
  String get courseLabel => '${course.code} · ${course.title} (${course.term})';
}

class CampusReminders {
  CampusReminders({
    required this.ownerId,
    required this.timeZone,
    required this.week,
    required Iterable<CampusReminderItem> assignments,
    required Iterable<CampusReminderItem> events,
    required Iterable<CampusReminderItem> classes,
  }) : assignments = List.unmodifiable(assignments),
       events = List.unmodifiable(events),
       classes = List.unmodifiable(classes);
  final String ownerId, timeZone;
  final CalendarSelection week;
  final List<CampusReminderItem> assignments, events, classes;
}

/// Exams are timed, course-linked calendar records. Their reminder identity is
/// the event ID; titles are never used to infer a source type or link.
abstract final class CampusReminderCalculator {
  static CampusReminders compute(
    PlanningRecords records,
    DateTime now, {
    DateTime? weekOf,
    String? timeZone,
  }) {
    final zone = timeZone ?? records.timeZone;
    final today = CalendarCalculator.local(now, zone);
    final todayKey =
        '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    final week = CalendarSelection(weekOf ?? today, view: CalendarView.week);
    final courses = {
      for (final c in records.courses.where((c) => !c.archived))
        c.metadata.id: c,
    };
    final assignments = <CampusReminderItem>[];
    for (final task in records.tasks) {
      final course = courses[task.courseId];
      if (task.mode != TaskMode.campus ||
          task.archived ||
          task.status == TaskStatus.completed ||
          course == null) {
        continue;
      }
      if (task.dueDate != null
          ? task.dueDate!.compareTo(todayKey) < 0
          : !(task.dueAt?.isAfter(now) ?? false)) {
        continue;
      }
      assignments.add(
        CampusReminderItem(ReminderTargets.task(task.toDomain())!, course),
      );
    }
    final events = <CampusReminderItem>[];
    for (final event in records.calendar) {
      final course = courses[event.sourceId];
      if (event.mode != TaskMode.campus ||
          event.archived ||
          event.sourceType != CalendarSource.course ||
          course == null ||
          !event.startsAt.isAfter(now)) {
        continue;
      }
      events.add(
        CampusReminderItem(
          ReminderTarget(
            ReminderSource(
              mode: TaskMode.campus,
              kind: CalendarEntryKind.calendar,
              id: event.metadata.id,
            ),
            event.title,
            at: event.startsAt,
          ),
          course,
        ),
      );
    }
    final meetings = {
      for (final m in records.meetings.where((m) => !m.archived))
        m.metadata.id: m,
    };
    final calendar = {for (final e in records.calendar) e.metadata.id: e};
    final classes = <String, CampusReminderItem>{};
    final page = CalendarCalculator.compute(
      records,
      TaskMode.campus,
      week,
      timeZone: zone,
    );
    for (final entry in page.days.expand((day) => day.entries)) {
      final meeting = entry.kind == CalendarEntryKind.meeting
          ? meetings[entry.id]
          : entry.kind == CalendarEntryKind.calendar &&
                calendar[entry.id]?.sourceType == CalendarSource.meeting
          ? meetings[calendar[entry.id]!.sourceId]
          : null;
      final course = courses[meeting?.courseId];
      if (course == null || entry.at == null || !entry.at!.isAfter(now)) {
        continue;
      }
      final source = ReminderSource(
        mode: TaskMode.campus,
        kind: entry.kind,
        id: entry.id,
        occurrenceDate: entry.occurrenceDate,
      );
      classes[source.key] = CampusReminderItem(
        ReminderTarget(source, entry.title, at: entry.at),
        course,
      );
    }
    int compare(CampusReminderItem a, CampusReminderItem b) {
      final left =
          a.target.date ??
          CalendarCalculator.local(
            a.target.at!,
            zone,
          ).toIso8601String().substring(0, 10);
      final right =
          b.target.date ??
          CalendarCalculator.local(
            b.target.at!,
            zone,
          ).toIso8601String().substring(0, 10);
      var order = left.compareTo(right);
      if (order == 0) {
        order = a.target.at == null
            ? (b.target.at == null ? 0 : 1)
            : b.target.at == null
            ? -1
            : a.target.at!.compareTo(b.target.at!);
      }
      return order == 0
          ? a.target.source.key.compareTo(b.target.source.key)
          : order;
    }

    assignments.sort(compare);
    events.sort(compare);
    final sortedClasses = classes.values.toList()..sort(compare);
    return CampusReminders(
      ownerId: records.ownerId,
      timeZone: zone,
      week: week,
      assignments: assignments,
      events: events,
      classes: sortedClasses,
    );
  }
}
