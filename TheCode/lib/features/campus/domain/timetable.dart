import '../../../core/domain/field_validation.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/tasks/domain/task_deadline.dart';
import '../../shared/tasks/domain/task_mode.dart';
import 'meeting_form.dart';
import 'schedule_conflicts.dart';

DateTime _monday(DateTime day) =>
    CalendarSelection(day, view: CalendarView.week).start;

DateTime? parseTimetableWeek(String? value) =>
    validateDate(value, required: true) == null
    ? _monday(DateTime.parse('${value}T00:00:00Z'))
    : null;

String timetableLocation([DateTime? day]) => day == null
    ? '/campus/classes'
    : '/campus/classes?week=${TaskDeadline.dateKey(_monday(day))}';

class TimetableEntry {
  const TimetableEntry({
    required this.course,
    required this.meeting,
    required this.occurrence,
    required this.start,
    required this.end,
  });

  final CourseDocument course;
  final MeetingDocument meeting;
  final CalendarEntry occurrence;
  final DateTime start, end;

  // Split at display-zone midnight. An end exactly at midnight belongs
  // only to the preceding date, just as in the shared calendar.
  String hoursOn(DateTime date) {
    final from = calendarDate(start).isBefore(date)
        ? '00:00'
        : meetingTime(start.hour * 60 + start.minute);
    final until = calendarDate(end).isAfter(date)
        ? '24:00'
        : meetingTime(end.hour * 60 + end.minute);
    return '$from–$until';
  }
}

class TimetableDay {
  TimetableDay(this.date, Iterable<TimetableEntry> entries)
    : entries = List.unmodifiable(entries);
  final DateTime date;
  final List<TimetableEntry> entries;
}

class Timetable {
  Timetable._(
    this.week,
    this.today,
    this.timeZone,
    this.conflicts,
    List<TimetableDay> days,
  ) : days = List.unmodifiable(days);

  final CalendarSelection week;
  final DateTime today;
  final String timeZone;
  final List<TimetableDay> days;
  final List<ScheduleConflict> conflicts;
  bool get isEmpty => days.every((d) => d.entries.isEmpty);

  static Timetable compute(
    PlanningRecords records,
    DateTime now, {
    DateTime? week,
    String? timeZone,
  }) {
    final zone = timeZone ?? records.timeZone;
    final today = calendarDate(CalendarCalculator.local(now, zone));
    final selection = CalendarSelection(
      _monday(week ?? today),
      view: CalendarView.week,
    );
    final courses = {
      for (final c in records.courses)
        if (!c.archived) c.metadata.id: c,
    };
    final meetings = {
      for (final m in records.meetings)
        if (!m.archived && courses.containsKey(m.courseId)) m.metadata.id: m,
    };

    bool isMeetingBlock(CalendarDocument event) {
      if (event.mode != TaskMode.campus ||
          event.archived ||
          event.sourceType != CalendarSource.meeting) {
        return false;
      }
      final meeting = meetings[event.sourceId];
      if (meeting == null) return false;
      return CampusSchedule.inTerm(event, meeting);
    }

    // Reuse calendar recurrence, DST handling, override identity and ordering.
    // Exclude other calendar sources before constructing the day groups.
    final page = CalendarCalculator.compute(
      PlanningRecords(
        ownerId: records.ownerId,
        timeZone: zone,
        courses: courses.values.toList(),
        meetings: meetings.values.toList(),
        calendar: records.calendar.where(isMeetingBlock).toList(),
      ),
      TaskMode.campus,
      selection,
    );
    TimetableEntry resolve(CalendarEntry event) {
      final meeting = meetings[event.sourceId ?? event.id]!;
      return TimetableEntry(
        course: courses[meeting.courseId]!,
        meeting: meeting,
        occurrence: event,
        start: CalendarCalculator.local(event.at!, zone),
        end: CalendarCalculator.local(event.until!, zone),
      );
    }

    final conflicts = CampusSchedule(records).forWeek(selection, zone);
    return Timetable._(selection, today, zone, conflicts, [
      for (final day in page.days)
        if (day.date.year <= 9999)
          TimetableDay(day.date, day.entries.map(resolve)),
    ]);
  }
}
