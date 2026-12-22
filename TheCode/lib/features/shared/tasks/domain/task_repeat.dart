import '../../../../core/domain/field_validation.dart';

enum RepeatFrequency {
  daily('Daily'),
  weekly('Weekly');

  const RepeatFrequency(this.label);
  final String label;
}

/// Calendar components are stored in UTC containers so DST cannot add or
/// remove a day. Inputs are already local dates in the source's time zone.
class LocalRepeat {
  LocalRepeat(this.start, Iterable<int> days)
    : weekdays = Set.unmodifiable(days) {
    if (validateDate(start, required: true) != null ||
        weekdays.isEmpty ||
        weekdays.any((day) => day < 1 || day > 7)) {
      throw const FormatException('Invalid repeat schedule.');
    }
  }
  final String start;
  final Set<int> weekdays;
  static const daily = [1, 2, 3, 4, 5, 6, 7];
  static DateTime parse(String date) => DateTime.parse('${date}T00:00:00Z');
  static String key(DateTime date) => date.toIso8601String().substring(0, 10);
  bool includes(String date) =>
      date.compareTo(start) >= 0 &&
      validateDate(date, required: true) == null &&
      weekdays.contains(parse(date).weekday);

  /// Half-open local date range. The first day is inclusive, the end exclusive.
  Iterable<String> between(DateTime first, DateTime end) sync* {
    var day = DateTime.utc(first.year, first.month, first.day);
    final stop = DateTime.utc(end.year, end.month, end.day);
    final anchor = parse(start);
    if (day.isBefore(anchor)) day = anchor;
    for (
      ;
      day.isBefore(stop) && day.year <= 9999;
      day = day.add(const Duration(days: 1))
    ) {
      if (weekdays.contains(day.weekday)) yield key(day);
    }
  }
}

/// One series per task. Only completed dates are retained across occurrences.
/// A weekly deadline falls on the weekday of the first due date.
class TaskRepeat {
  TaskRepeat(
    this.frequency,
    this.start, {
    Iterable<String> completed = const [],
  }) : completed = Set.unmodifiable(completed) {
    if (validateDate(start, required: true) != null ||
        this.completed.length != completed.length ||
        this.completed.any((d) => !schedule.includes(d))) {
      throw const FormatException('Invalid task repeat dates.');
    }
  }

  final RepeatFrequency frequency;
  final String start;
  final Set<String> completed;
  late final LocalRepeat schedule = LocalRepeat(
    start,
    frequency == RepeatFrequency.daily
        ? LocalRepeat.daily
        : [LocalRepeat.parse(start).weekday],
  );

  String activeDate(String today) {
    if (today.compareTo(start) <= 0) return start;
    if (frequency == RepeatFrequency.daily) return today;
    final date = LocalRepeat.parse(today);
    return LocalRepeat.key(
      date.subtract(
        Duration(days: (date.weekday - schedule.weekdays.single) % 7),
      ),
    );
  }

  TaskRepeat record(String date, bool done) {
    if (!schedule.includes(date)) {
      throw const FormatException('Invalid occurrence.');
    }
    if (completed.contains(date) == done) return this;
    final dates = {...completed};
    if (done) {
      dates.add(date);
    } else {
      dates.remove(date);
    }
    return TaskRepeat(frequency, start, completed: dates);
  }

  factory TaskRepeat.fromFields(Object? value) {
    if (value is! Map ||
        value.length != 3 ||
        value['start'] is! String ||
        value['completed'] is! List ||
        !(value['completed'] as List).every((d) => d is String)) {
      throw const FormatException('Invalid repeat rule.');
    }
    final frequency = RepeatFrequency.values
        .where((f) => f.name == value['frequency'])
        .firstOrNull;
    if (frequency == null) {
      throw const FormatException('Unknown repeat frequency.');
    }
    return TaskRepeat(
      frequency,
      value['start'] as String,
      completed: (value['completed'] as List).cast<String>(),
    );
  }

  Map<String, Object> toFields() => Map.unmodifiable({
    'frequency': frequency.name,
    'start': start,
    'completed': List<String>.unmodifiable(completed.toList()..sort()),
  });
}
