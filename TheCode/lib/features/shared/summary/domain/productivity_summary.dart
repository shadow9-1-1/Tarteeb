import 'package:timezone/timezone.dart' as tz;

import '../../../../core/domain/field_validation.dart';
import '../../planning/domain/planning_document.dart';
import '../../settings/domain/profile_preferences.dart';
import '../../tasks/domain/task.dart';
import '../../tasks/domain/task_mode.dart';

class SummaryRange {
  const SummaryRange(this.from, this.until);
  final String from, until;
  String? get error {
    if (validateDate(from, required: true) != null ||
        validateDate(until, required: true) != null) {
      return 'Enter valid start and end dates as YYYY-MM-DD.';
    }
    return from.compareTo(until) > 0
        ? 'The end date must be on or after the start date.'
        : null;
  }

  static String dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  factory SummaryRange.lastSevenDays(DateTime now, String timeZone) {
    if (!ProfilePreferences.validTimeZone(timeZone)) {
      throw const FormatException('Invalid time zone.');
    }
    final local = tz.TZDateTime.from(now, tz.getLocation(timeZone));
    return SummaryRange(
      dateKey(DateTime.utc(local.year, local.month, local.day - 6)),
      dateKey(local),
    );
  }
  static SummaryRange? parse(Map<String, String> values) =>
      !values.containsKey('from') && !values.containsKey('until')
      ? null
      : SummaryRange(values['from'] ?? '', values['until'] ?? '');
  String location(TaskMode mode) => Uri(
    path: '/${mode.name}/summary',
    queryParameters: {'from': from, 'until': until},
  ).toString();
  @override
  bool operator ==(Object other) =>
      other is SummaryRange && from == other.from && until == other.until;
  @override
  int get hashCode => Object.hash(from, until);
}

class SummaryRecords {
  SummaryRecords({
    required this.ownerId,
    required this.mode,
    required this.timeZone,
    required List<Task> tasks,
    required List<FocusDocument> sessions,
    List<HabitDocument> habits = const [],
  }) : tasks = List.unmodifiable(tasks),
       habits = List.unmodifiable(habits.where((h) => !h.archived)),
       sessions = List.unmodifiable(sessions) {
    if (!ProfilePreferences.validTimeZone(timeZone) ||
        tasks.any((task) => task.mode != mode) ||
        habits.any((h) => h.mode != mode || h.metadata.ownerId != ownerId) ||
        habits.map((h) => h.metadata.id).toSet().length != habits.length ||
        sessions.any(
          (session) =>
              session.mode != mode || session.metadata.ownerId != ownerId,
        ) ||
        tasks.map((task) => task.id).toSet().length != tasks.length ||
        sessions.map((session) => session.metadata.id).toSet().length !=
            sessions.length) {
      throw const FormatException('Invalid summary records.');
    }
  }
  final String ownerId, timeZone;
  final TaskMode mode;
  final List<Task> tasks;
  final List<FocusDocument> sessions;
  final List<HabitDocument> habits;
}

abstract interface class ProductivitySummaryRepository {
  String get ownerId;
  Future<SummaryRecords> read(TaskMode mode);
}

class ProductivitySummary {
  ProductivitySummary._(
    this.ownerId,
    this.habits,
    this.range,
    this.mode,
    this.timeZone,
    List<Task> tasks,
    List<FocusDocument> sessions,
    this.undatedCompletedTasks,
  ) : completedTasks = List.unmodifiable(tasks),
      focusSessions = List.unmodifiable(sessions);
  final SummaryRange range;
  final String ownerId;
  final List<HabitDocument> habits;
  final TaskMode mode;
  final String timeZone;
  final List<Task> completedTasks;
  final List<FocusDocument> focusSessions;
  final int undatedCompletedTasks;
  int get focusSeconds =>
      focusSessions.fold(0, (sum, session) => sum + session.durationSeconds);
  bool get isEmpty => completedTasks.isEmpty && focusSessions.isEmpty;
  String get focusTimeLabel => formatDuration(focusSeconds);
  static String formatDuration(int seconds) =>
      '${seconds ~/ 3600}h ${(seconds % 3600) ~/ 60}m ${seconds % 60}s';

  static ProductivitySummary compute(
    SummaryRecords records,
    SummaryRange range, {
    String? timeZone,
  }) {
    if (range.error case final error?) throw FormatException(error);
    final zoneName = timeZone ?? records.timeZone;
    if (!ProfilePreferences.validTimeZone(zoneName)) {
      throw const FormatException('Invalid time zone.');
    }
    final zone = tz.getLocation(zoneName);
    final from = LocalRepeat.parse(range.from),
        until = LocalRepeat.parse(range.until);
    final start = tz.TZDateTime(zone, from.year, from.month, from.day);
    final end = tz.TZDateTime(zone, until.year, until.month, until.day + 1);
    bool inRange(DateTime value) =>
        !value.isBefore(start) && value.isBefore(end);
    // A repeated task has one durable check per local occurrence. Its latest
    // server stamp describes the saved row and must not add another completion.
    final tasks = <Task>[];
    for (final task in records.tasks) {
      if (task.repeat case final rule? when records.mode == TaskMode.personal) {
        for (final date in rule.completed) {
          if (date.compareTo(range.from) >= 0 &&
              date.compareTo(range.until) <= 0) {
            tasks.add(task.onDay(date));
          }
        }
      } else if (task.isCompleted &&
          task.completedAt != null &&
          inRange(task.completedAt!)) {
        tasks.add(task);
      }
    }
    String dateOf(Task task) => task.repeat != null
        ? task.dueDate!
        : SummaryRange.dateKey(tz.TZDateTime.from(task.completedAt!, zone));
    tasks.sort((a, b) {
      final day = dateOf(b).compareTo(dateOf(a));
      if (day != 0) return day;
      final time =
          (b.repeat == null ? b.completedAt!.microsecondsSinceEpoch : 0)
              .compareTo(
                a.repeat == null ? a.completedAt!.microsecondsSinceEpoch : 0,
              );
      return time != 0 ? time : a.id.compareTo(b.id);
    });
    final sessions =
        records.sessions
            .where((session) => !session.archived && inRange(session.endedAt))
            .toList()
          ..sort((a, b) {
            final order = b.endedAt.compareTo(a.endedAt);
            return order == 0 ? a.metadata.id.compareTo(b.metadata.id) : order;
          });
    return ProductivitySummary._(
      records.ownerId,
      records.habits,
      range,
      records.mode,
      zoneName,
      tasks,
      sessions,
      records.tasks
          .where(
            (task) =>
                task.repeat == null &&
                task.isCompleted &&
                task.completedAt == null,
          )
          .length,
    );
  }

  String localDate(DateTime value) =>
      SummaryRange.dateKey(tz.TZDateTime.from(value, tz.getLocation(timeZone)));
}
