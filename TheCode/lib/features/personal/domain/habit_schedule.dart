import 'package:timezone/timezone.dart' as tz;

import '../../../core/domain/field_validation.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/settings/domain/profile_preferences.dart';

enum HabitField { title, weekdays, startDate, reminder, timeZone, notes }

const weekdayLabels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

class HabitForm {
  HabitForm({
    required this.title,
    this.notes = '',
    required Iterable<int> weekdays,
    required this.startDate,
    required this.timeZone,
    this.reminder = '',
  }) : weekdays = List.unmodifiable(weekdays);
  final String title, notes, startDate, timeZone, reminder;
  final List<int> weekdays;
  Map<HabitField, String> get errors {
    final candidates = <HabitField, String?>{
      HabitField.title: title.trim().isEmpty
          ? 'Enter a habit title.'
          : title.trim().length > 160
          ? 'Use no more than 160 characters.'
          : null,
      HabitField.weekdays: weekdays.isEmpty
          ? 'Select at least one weekday.'
          : weekdays.length > 7 ||
                weekdays.toSet().length != weekdays.length ||
                weekdays.any((d) => d < 1 || d > 7)
          ? 'Choose distinct weekdays from Monday to Sunday.'
          : null,
      HabitField.startDate: validateDate(startDate.trim(), required: true),
      HabitField.reminder: validateTime(reminder.trim()),
      HabitField.timeZone: ProfilePreferences.validTimeZone(timeZone.trim())
          ? null
          : 'Enter a valid time zone, such as Africa/Cairo.',
      HabitField.notes: notes.trim().length > 10000
          ? 'Use no more than 10000 characters.'
          : null,
    };
    return Map.unmodifiable({
      for (final e in candidates.entries)
        if (e.value != null) e.key: e.value!,
    });
  }

  HabitDocument document(DocumentMetadata metadata) {
    if (errors.isNotEmpty) throw FormatException(errors.values.first);
    final time = reminder.trim();
    final days = weekdays.toList()..sort();
    return HabitDocument(
      metadata: metadata,
      title: title.trim(),
      notes: notes.trim(),
      weekdays: days,
      startDate: startDate.trim(),
      timeZone: timeZone.trim(),
      reminderMinute: time.isEmpty
          ? null
          : int.parse(time.substring(0, 2)) * 60 + int.parse(time.substring(3)),
    );
  }
}

class HabitOccurrence {
  const HabitOccurrence(this.date, this.reminderAt, {this.skipped = false});
  final String date;
  final DateTime? reminderAt;
  final bool skipped;
}

abstract final class HabitSchedule {
  static String time(int? minute) => minute == null
      ? ''
      : '${(minute ~/ 60).toString().padLeft(2, '0')}:${(minute % 60).toString().padLeft(2, '0')}';
  static String frequency(HabitDocument habit) => habit.weekdays.length == 7
      ? 'Daily'
      : habit.weekdays.length == 1
      ? 'Weekly'
      : '${habit.weekdays.length} days each week';
  static String days(HabitDocument habit) => (habit.weekdays.toList()..sort())
      .map((d) => weekdayLabels[d - 1])
      .join(', ');

  /// Dates are in the habit's saved zone. A DST gap skips the reminder, not the habit.
  static List<HabitOccurrence> next(
    HabitDocument habit,
    DateTime now, {
    int count = 7,
  }) {
    if (count < 1 || count > 31) {
      throw ArgumentError('Choose 1–31 occurrences.');
    }
    if (habit.archived) return const [];
    final local = CalendarCalculator.local(now, habit.timeZone);
    var day = DateTime.utc(local.year, local.month, local.day);
    final start = DateTime.parse('${habit.startDate}T00:00:00Z');
    if (day.isBefore(start)) day = start;
    final result = <HabitOccurrence>[];
    for (final key in habit.schedule.between(
      day,
      day.add(Duration(days: (count + 1) * 7)),
    )) {
      if (result.length == count) break;
      final date = DateTime.parse('${key}T00:00:00Z');
      final midnight = tz.TZDateTime(
        local.location,
        date.year,
        date.month,
        date.day,
      );
      if (midnight.day != date.day) continue;
      final minute = habit.reminderMinute;
      DateTime? at;
      var skipped = false;
      if (minute != null) {
        final wall = tz.TZDateTime(
          local.location,
          date.year,
          date.month,
          date.day,
          minute ~/ 60,
          minute % 60,
        );
        skipped =
            wall.year != date.year ||
            wall.month != date.month ||
            wall.day != date.day ||
            wall.hour != minute ~/ 60 ||
            wall.minute != minute % 60;
        if (!skipped) at = wall.toUtc();
      }
      result.add(HabitOccurrence(key, at, skipped: skipped));
    }
    return List.unmodifiable(result);
  }

  static bool same(HabitDocument a, HabitDocument b) =>
      a.title == b.title &&
      a.notes == b.notes &&
      a.startDate == b.startDate &&
      a.timeZone == b.timeZone &&
      a.reminderMinute == b.reminderMinute &&
      a.archived == b.archived &&
      a.weekdays.length == b.weekdays.length &&
      a.weekdays.toSet().containsAll(b.weekdays);
}
