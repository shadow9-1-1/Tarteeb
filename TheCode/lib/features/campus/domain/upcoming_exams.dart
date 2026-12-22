import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/tasks/domain/task_mode.dart';

class ExamCountdown {
  ExamCountdown._(
    this.course,
    this.exam,
    this.localStart,
    this.inProgress,
    this.remaining,
  );

  final CourseDocument course;
  final CalendarDocument exam;
  final DateTime localStart;
  final bool inProgress;
  final Duration remaining;

  // Round up to the next displayed unit so a future exam never shows zero.
  bool get _lastMinute => remaining <= const Duration(minutes: 1);
  int get _unit => _lastMinute
      ? Duration.microsecondsPerSecond
      : Duration.microsecondsPerMinute;
  int get _ticks => (remaining.inMicroseconds - 1) ~/ _unit + 1;
  Duration get nextChange =>
      Duration(microseconds: remaining.inMicroseconds - (_ticks - 1) * _unit);

  List<(int, String)> get countdownParts {
    final ticks = _ticks;
    if (_lastMinute) return [ticks == 60 ? (1, 'min') : (ticks, 'sec')];
    final days = ticks ~/ 1440, hours = ticks ~/ 60 % 24, minutes = ticks % 60;
    return [
      if (days > 0) (days, days == 1 ? 'day' : 'days'),
      if (hours > 0) (hours, 'hr'),
      if (minutes > 0) (minutes, 'min'),
    ];
  }

  String get countdown =>
      countdownParts.map((part) => '${part.$1} ${part.$2}').join(' ');

  String get label =>
      inProgress ? 'In progress · $countdown left' : 'Starts in $countdown';
}

/// Half-open intervals keep an exam visible until its exact end. Elapsed time
/// uses instants, independent of display zone, DST and calendar boundaries.
class UpcomingExams {
  UpcomingExams._(this.timeZone, List<ExamCountdown> entries, this.nextChange)
    : entries = List.unmodifiable(entries);

  final String timeZone;
  final List<ExamCountdown> entries;
  final Duration? nextChange;

  static UpcomingExams compute(
    PlanningRecords records,
    DateTime now, {
    String? timeZone,
  }) {
    final zone = timeZone ?? records.timeZone;
    final courses = {
      for (final course in records.courses)
        if (!course.archived) course.metadata.id: course,
    };
    final entries = <ExamCountdown>[];
    Duration? next;
    for (final exam in records.calendar) {
      if (!exam.isExam ||
          exam.mode != TaskMode.campus ||
          exam.sourceType != CalendarSource.course ||
          exam.archived ||
          !exam.endsAt.isAfter(now)) {
        continue;
      }
      final course = courses[exam.sourceId];
      if (course == null) continue;
      final active = !exam.startsAt.isAfter(now);
      final entry = ExamCountdown._(
        course,
        exam,
        CalendarCalculator.local(exam.startsAt, zone),
        active,
        (active ? exam.endsAt : exam.startsAt).difference(now),
      );
      entries.add(entry);
      final delay = entry.nextChange;
      if (next == null || delay < next) next = delay;
    }
    entries.sort((a, b) {
      final order = a.exam.startsAt.compareTo(b.exam.startsAt);
      return order != 0
          ? order
          : a.exam.metadata.id.compareTo(b.exam.metadata.id);
    });
    return UpcomingExams._(zone, entries, next);
  }
}
