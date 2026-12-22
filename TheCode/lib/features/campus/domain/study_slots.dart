import 'dart:math';

import 'package:timezone/timezone.dart' as tz;

import '../../../core/domain/field_validation.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/domain/planning_records.dart';
import 'schedule_conflicts.dart';

class StudySlot {
  const StudySlot(this.start, this.duration);
  final tz.TZDateTime start;
  final Duration duration;
  DateTime get end => start.add(duration);
  int get minute => start.hour * 60 + start.minute;
}

class StudyWindow {
  const StudyWindow({
    this.from = '08:00',
    this.until = '20:00',
    this.minutes = '25',
  });
  final String from, until, minutes;

  int _minute(String text) {
    final parts = text.trim().split(':');
    return int.parse(parts.first) * 60 + int.parse(parts.last);
  }

  String? get error {
    if (validateTime(from.trim(), required: true) != null ||
        (until.trim() != '24:00' &&
            validateTime(until.trim(), required: true) != null)) {
      return 'Enter daily hours as HH:mm using the 24-hour clock.';
    }
    final available = _minute(until) - _minute(from);
    if (available <= 0) return 'End time must be after start time.';
    final length = int.tryParse(minutes.trim());
    if (!RegExp(r'^[0-9]+$').hasMatch(minutes.trim()) ||
        length == null ||
        length < 1 ||
        length > 180) {
      return 'Enter 1 to 180 whole minutes.';
    }
    if (length > available) {
      return 'Choose a shorter session or widen the daily hours.';
    }
    return null;
  }

  /// Earliest bookable minute in each free interval over seven local dates.
  /// The cursor only advances, so nested or overlapping blocks count once.
  List<StudySlot> suggest(PlanningRecords records, DateTime now) {
    final issue = error;
    if (issue != null) throw FormatException(issue);
    final duration = Duration(minutes: int.parse(minutes.trim()));
    final first = _minute(from), last = _minute(until) - duration.inMinutes;
    final local = CalendarCalculator.local(now, records.timeZone);
    tz.TZDateTime day(int i) =>
        tz.TZDateTime(local.location, local.year, local.month, local.day + i);
    final entries = CampusSchedule(records).between(now, day(7)).toList()
      ..sort((a, b) => a.at!.compareTo(b.at!));
    final slots = <StudySlot>[];
    for (var i = 0; i < 7; i++) {
      final date = day(i), tomorrow = day(i + 1);
      DateTime cursor = i == 0 ? now : date;
      void offer(DateTime limit) {
        if (limit.difference(cursor) < duration) return;
        final earliest = tz.TZDateTime.from(cursor, local.location);
        final minute = earliest.hour * 60 + earliest.minute;
        for (var m = max(first, minute); m <= last; m++) {
          final start = CalendarCalculator.wallTime(date, m);
          if (start == null || start.isBefore(cursor) || !start.isAfter(now)) {
            continue;
          }
          final end = start.add(duration);
          if (end.isAfter(limit)) return;
          // Keep displayed wall-clock length equal to the focus duration.
          if (end.timeZoneOffset != start.timeZoneOffset) continue;
          slots.add(StudySlot(start, duration));
          return;
        }
      }

      for (final block in entries) {
        if (!block.at!.isBefore(tomorrow) || !cursor.isBefore(tomorrow)) break;
        if (!block.until!.isAfter(cursor)) continue;
        offer(block.at!);
        cursor = block.until!;
      }
      offer(tomorrow);
    }
    return List.unmodifiable(slots);
  }
}
