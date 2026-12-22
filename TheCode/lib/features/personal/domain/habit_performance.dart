import '../../shared/planning/domain/planning_document.dart';
import '../../shared/summary/domain/productivity_summary.dart';
import '../../shared/tasks/domain/task_repeat.dart';
import 'habit_completion.dart';

class HabitResult {
  const HabitResult(this.habit, this.completed, this.scheduled);
  final HabitDocument habit;
  final int completed, scheduled;
  double get fraction => completed / scheduled;
}

/// One opportunity per active habit and scheduled local date. The same
/// inclusive date labels apply in each habit's zone, as in its progress log.
class HabitPerformance {
  HabitPerformance._(List<HabitResult> rows) : rows = List.unmodifiable(rows);
  final List<HabitResult> rows;
  late final int completed = rows.fold<int>(
    0,
    (sum, row) => sum + row.completed,
  );
  late final int scheduled = rows.fold<int>(
    0,
    (sum, row) => sum + row.scheduled,
  );
  int? get percent =>
      scheduled == 0 ? null : (100 * completed / scheduled).round();

  static HabitPerformance compute({
    required String ownerId,
    required SummaryRange range,
    required DateTime now,
    required Iterable<HabitDocument> habits,
    required Map<String, List<HabitCompletion>> logs,
  }) {
    if (range.error case final error?) throw FormatException(error);
    final rows = <HabitResult>[];
    final seen = <String>{};
    for (final habit in habits) {
      final id = habit.metadata.id;
      if (habit.metadata.ownerId != ownerId || !seen.add(id)) {
        throw const FormatException(
          'Invalid habit ownership or duplicate habit.',
        );
      }
      if (habit.archived) continue;
      final today = HabitProgress.today(habit, now);
      final from = range.from.compareTo(habit.startDate) < 0
          ? habit.startDate
          : range.from;
      final until = range.until.compareTo(today) > 0 ? today : range.until;
      if (from.compareTo(until) > 0) continue;
      final first = LocalRepeat.parse(from);
      final days = LocalRepeat.parse(until).difference(first).inDays + 1;
      // Count complete weeks and the remainder without enumerating years of dates.
      final scheduled =
          days ~/ 7 * habit.weekdays.length +
          habit.weekdays
              .where((weekday) => (weekday - first.weekday) % 7 < days % 7)
              .length;
      if (scheduled == 0) continue;
      final completed = <String>{};
      for (final log in logs[id] ?? const <HabitCompletion>[]) {
        if (log.ownerId != ownerId || log.habitId != id) {
          throw const FormatException('Invalid completion owner or habit.');
        }
        if (log.date.compareTo(from) < 0 ||
            log.date.compareTo(until) > 0 ||
            !habit.schedule.includes(log.date)) {
          continue;
        }
        if (log.completed) {
          completed.add(log.date);
        } else {
          completed.remove(log.date);
        }
      }
      rows.add(HabitResult(habit, completed.length, scheduled));
    }
    rows.sort((a, b) {
      final order = a.habit.title.toLowerCase().compareTo(
        b.habit.title.toLowerCase(),
      );
      return order != 0
          ? order
          : a.habit.metadata.id.compareTo(b.habit.metadata.id);
    });
    return HabitPerformance._(rows);
  }
}
