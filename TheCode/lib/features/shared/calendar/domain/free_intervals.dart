import 'package:timezone/timezone.dart' as tz;

import '../../../../core/domain/field_validation.dart';
import '../../planning/domain/planning_records.dart';
import 'calendar.dart';

typedef BusyEntries = Iterable<CalendarEntry> Function(
  PlanningRecords records,
  DateTime start,
  DateTime end,
);

typedef TimeInterval = ({DateTime start, DateTime end});

/// One civil date, interpreted in the calendar's displayed time zone.
abstract final class FreeIntervals {
  static TimeInterval window({
    required String date,
    required String from,
    required String until,
    required String zone,
  }) {
    final issue = validateDate(date, required: true);
    if (issue != null) throw FormatException(issue);
    if (validateTime(from, required: true) != null ||
        (until != '24:00' && validateTime(until, required: true) != null)) {
      throw const FormatException(
        'Use HH:mm for both hours. Only the end can be 24:00.',
      );
    }
    if (from.compareTo(until) >= 0) {
      throw const FormatException('End time must be after start time.');
    }
    final day = DateTime.parse('${date}T00:00:00Z');
    final location = CalendarCalculator.local(day, zone).location;
    final local = tz.TZDateTime(location, day.year, day.month, day.day);
    tz.TZDateTime resolve(String value) {
      final minute =
          int.parse(value.substring(0, 2)) * 60 + int.parse(value.substring(3));
      final at = CalendarCalculator.wallTime(local, minute);
      if (calendarDate(local) != day || at == null) {
        throw FormatException(
          '$value does not exist on this date in $zone. Choose another time.',
        );
      }
      return at;
    }

    return (start: resolve(from), end: resolve(until));
  }

  /// Return maximal, chronological gaps as UTC instants. Advancing the
  /// cursor past the furthest busy end merges touching and nested events.
  static List<TimeInterval> between(
    DateTime start,
    DateTime end,
    Iterable<CalendarEntry> entries,
  ) {
    if (!end.isAfter(start)) {
      throw const FormatException('End time must be after start time.');
    }
    final busy = entries.where((entry) {
      final a = entry.at, b = entry.until;
      return a != null &&
          b != null &&
          b.isAfter(a) &&
          a.isBefore(end) &&
          b.isAfter(start);
    }).toList()..sort((a, b) => a.at!.compareTo(b.at!));
    final gaps = <TimeInterval>[];
    var cursor = start.toUtc();
    for (final entry in busy) {
      if (!entry.until!.isAfter(cursor)) continue;
      if (entry.at!.isAfter(cursor)) {
        gaps.add((start: cursor, end: entry.at!.toUtc()));
      }
      cursor = entry.until!.toUtc();
      if (!cursor.isBefore(end)) break;
    }
    if (cursor.isBefore(end)) gaps.add((start: cursor, end: end.toUtc()));
    return List.unmodifiable(gaps);
  }
}
