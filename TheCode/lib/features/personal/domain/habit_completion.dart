import '../../../core/domain/field_validation.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/settings/domain/profile_preferences.dart';

/// One immutable snapshot per habit/local date; undo retains the same record.
class HabitCompletion {
  HabitCompletion({
    required this.ownerId,
    required this.habitId,
    required this.date,
    required this.timeZone,
    required this.completed,
  }) {
    validateDocumentId(ownerId);
    validateDocumentId(habitId);
    if (validateDate(date, required: true) != null ||
        !ProfilePreferences.validTimeZone(timeZone)) {
      throw const FormatException('Invalid completion date or time zone.');
    }
  }
  final String ownerId, habitId, date, timeZone;
  final bool completed;
}

abstract interface class HabitCompletionRepository {
  String get ownerId;
  Future<List<HabitCompletion>> list(String habitId);
  Future<void> setCompleted(
    HabitDocument habit,
    String date,
    bool completed, {
    required DateTime now,
  });
}

abstract final class HabitProgress {
  static String today(HabitDocument habit, DateTime now) =>
      CalendarCalculator.local(
        now,
        habit.timeZone,
      ).toIso8601String().substring(0, 10);

  static bool scheduled(HabitDocument habit, String date) =>
      validateDate(date, required: true) == null &&
      date.compareTo(habit.startDate) >= 0 &&
      habit.weekdays.contains(DateTime.parse('${date}T00:00:00Z').weekday);

  static String? dateError(HabitDocument habit, String date, DateTime now) {
    final error = validateDate(date, required: true);
    if (error != null) return error;
    if (habit.archived) return 'Archived habits cannot be completed.';
    if (date.compareTo(today(habit, now)) > 0) {
      return 'Choose today or an earlier date in this habit’s time zone.';
    }
    if (date.compareTo(habit.startDate) < 0) {
      return 'Choose a date on or after the habit’s start date.';
    }
    if (!scheduled(habit, date)) {
      return 'This habit is not scheduled on that date.';
    }
    return null;
  }

  /// Today's uncompleted scheduled occurrence is still open. Earlier missed
  /// scheduled dates break the streak; rest days never count or break it.
  /// Schedule edits reinterpret dates using the current schedule, retaining logs.
  static int streak(
    HabitDocument habit,
    Iterable<HabitCompletion> logs,
    DateTime now,
  ) {
    if (habit.archived) return 0;
    final dates = {
      for (final log in logs)
        if (log.ownerId == habit.metadata.ownerId &&
            log.habitId == habit.metadata.id &&
            log.completed)
          log.date,
    };
    final current = today(habit, now);
    var day = DateTime.parse('${current}T00:00:00Z');
    var streak = 0;
    // At most one additional scheduled occurrence beyond the saved dates.
    for (var examined = 0; examined <= (dates.length + 1) * 7; examined++) {
      final key = day.toIso8601String().substring(0, 10);
      if (key.compareTo(habit.startDate) < 0) break;
      if (scheduled(habit, key)) {
        if (dates.contains(key)) {
          streak++;
        } else if (key != current) {
          break;
        }
      }
      if (day.year == 1 && day.month == 1 && day.day == 1) break;
      day = day.subtract(const Duration(days: 1));
    }
    return streak;
  }
}
