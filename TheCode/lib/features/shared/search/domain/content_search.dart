import 'package:timezone/timezone.dart' as tz;

import '../../planning/domain/planning_document.dart';
import '../../planning/domain/planning_records.dart';
import '../../tasks/domain/task_mode.dart';
import 'content_query.dart';

class ContentResult {
  const ContentResult(this.document, this.title, this.detail, this.dateLabel);
  final PlanningDocument document;
  final String title, detail, dateLabel;
  TaskMode get mode => document.mode!;
  String get kindLabel => switch (document) {
    TaskDocument() => 'Task',
    CourseDocument() => 'Course',
    CourseResourceDocument() => 'Course resource',
    MeetingDocument() => 'Meeting',
    HabitDocument() => 'Habit',
    GoalDocument() => 'Goal',
    ProjectDocument() => 'Project',
    QuickNoteDocument() => 'Quick note',
    RoutineDocument() => 'Routine',
    FocusDocument() => 'Focus session',
    CalendarDocument() => 'Calendar event',
    UserDocument() => throw StateError('Profiles are not searchable.'),
  };
}

abstract final class ContentSearch {
  static List<ContentResult> compute(
    Iterable<PlanningRecords> snapshots,
    ContentQuery query, {
    String? timeZone,
  }) {
    if (query.error case final error?) throw FormatException(error);
    final words = query.text.trim().toLowerCase().split(RegExp(r'\s+'));
    final results = <ContentResult>[];
    for (final records in snapshots) {
      final zone = tz.getLocation(timeZone ?? records.timeZone);
      final courses = {for (final c in records.courses) c.metadata.id: c};
      final tasks = {for (final t in records.tasks) t.metadata.id: t};
      for (final document in <PlanningDocument>[
        ...records.tasks,
        ...records.courses,
        ...records.meetings,
        ...records.habits,
        ...records.focus,
        ...records.calendar,
      ]) {
        if (document.archived ||
            query.mode != null && document.mode != query.mode) {
          continue;
        }
        if (query.status != null || query.priority != null) {
          if (document is! TaskDocument ||
              query.status != null && document.status != query.status ||
              query.priority != null && document.priority != query.priority) {
            continue;
          }
        }
        final (title, detail) = switch (document) {
          TaskDocument d => (
            d.title,
            [
              d.notes,
              d.category ?? '',
              ...d.tags,
              if (courses[d.courseId] case final c?) '${c.code} ${c.title}',
              ...d.checklist.items.map((item) => item.title),
            ].join(' '),
          ),
          CourseDocument d => (
            '${d.code} · ${d.title}',
            '${d.term} ${d.instructor} ${d.room}',
          ),
          CourseResourceDocument d => (d.url ?? 'Course note', d.notes),
          MeetingDocument d => (
            d.title,
            '${d.meetingKind.name} ${d.room} ${courses[d.courseId]?.title ?? ''} ${courses[d.courseId]?.code ?? ''}',
          ),
          HabitDocument d => (d.title, d.notes),
          GoalDocument d => (d.title, d.description),
          ProjectDocument d => (d.title, ''),
          QuickNoteDocument d => (d.body, ''),
          RoutineDocument d => (d.title, d.type.label),
          FocusDocument d => (
            'Focus session',
            '${d.durationSeconds ~/ 60} minutes ${tasks[d.taskId]?.title ?? ''} ${courses[d.courseId]?.title ?? ''}',
          ),
          CalendarDocument d => (d.title, d.notes),
          UserDocument() => throw StateError('Profiles are not searchable.'),
        };
        final searchable = '$title $detail'.toLowerCase();
        if (!words.every(searchable.contains)) continue;
        if ((query.from != null || query.until != null) &&
            !_matchesDate(document, query, zone)) {
          continue;
        }
        results.add(
          ContentResult(
            document,
            title,
            detail.trim(),
            _dateLabel(document, zone),
          ),
        );
      }
    }
    results.sort((a, b) {
      var order = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      if (order == 0) order = a.mode.index.compareTo(b.mode.index);
      if (order == 0) {
        order = a.document.kind.index.compareTo(b.document.kind.index);
      }
      return order == 0
          ? a.document.metadata.id.compareTo(b.document.metadata.id)
          : order;
    });
    return List.unmodifiable(results);
  }

  static String _day(DateTime value, tz.Location zone) {
    final local = tz.TZDateTime.from(value, zone);
    return '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
  }

  static String _dateLabel(PlanningDocument document, tz.Location zone) {
    String day(DateTime value) => _day(value, zone);
    const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return switch (document) {
      TaskDocument d =>
        d.dueDate != null
            ? 'Due ${d.dueDate}'
            : d.dueAt != null
            ? 'Due ${day(d.dueAt!)}'
            : d.startsAt != null
            ? 'Scheduled ${day(d.startsAt!)}'
            : 'No date',
      MeetingDocument d =>
        '${weekdays[d.weekday - 1]} · ${d.validFrom} to ${d.validUntil}',
      HabitDocument d =>
        '${d.weekdays.map((day) => weekdays[day - 1]).join(', ')} · From ${d.startDate}',
      CalendarDocument d => '${day(d.startsAt)} to ${day(d.endsAt)}',
      FocusDocument d => day(d.startedAt),
      _ => '',
    };
  }

  static bool _matchesDate(
    PlanningDocument d,
    ContentQuery q,
    tz.Location zone,
  ) {
    String day(DateTime value) => _day(value, zone);

    bool overlaps(String start, String end) =>
        (q.from == null || end.compareTo(q.from!) >= 0) &&
        (q.until == null || start.compareTo(q.until!) <= 0);
    bool interval(DateTime start, DateTime end) => overlaps(
      day(start),
      day(
        end.isAfter(start)
            ? end.subtract(const Duration(microseconds: 1))
            : end,
      ),
    );
    // Recurrence dates are calendar dates in the schedule's own time zone.
    bool recurrence(String start, String? end, List<int> weekdays) {
      final lower = q.from != null && q.from!.compareTo(start) > 0
          ? q.from!
          : start;
      final upper =
          end == null || q.until != null && q.until!.compareTo(end) < 0
          ? q.until
          : end;
      if (upper != null && lower.compareTo(upper) > 0) return false;
      final first = DateTime.parse('${lower}T00:00:00Z');
      for (var offset = 0; offset < 7; offset++) {
        final date = first.add(Duration(days: offset));
        if (upper != null &&
            date.toIso8601String().substring(0, 10).compareTo(upper) > 0) {
          break;
        }
        if (weekdays.contains(date.weekday)) return true;
      }
      return false;
    }

    return switch (d) {
      TaskDocument() =>
        d.dueDate != null
            ? overlaps(d.dueDate!, d.dueDate!)
            : d.dueAt != null
            ? overlaps(day(d.dueAt!), day(d.dueAt!))
            : d.startsAt != null
            ? interval(d.startsAt!, d.endsAt ?? d.startsAt!)
            : false,
      CalendarDocument() => interval(d.startsAt, d.endsAt),
      FocusDocument() => interval(d.startedAt, d.endedAt),
      MeetingDocument() => recurrence(d.validFrom, d.validUntil, [d.weekday]),
      HabitDocument() => recurrence(d.startDate, null, d.weekdays),
      _ => false,
    };
  }
}
