import '../../tasks/domain/task_deadline.dart';
import '../domain/calendar.dart';

String _offset(DateTime local) {
  final minutes = local.timeZoneOffset.inMinutes;
  String two(int value) => value.toString().padLeft(2, '0');
  return 'UTC${minutes < 0 ? '-' : '+'}${two(minutes.abs() ~/ 60)}:${two(minutes.abs() % 60)}';
}

/// Local clocks can run backwards across a transition. Show both offsets
/// whenever the endpoints use different ones, preserving localized labels.
String localTimeLabel(
  DateTime instant,
  String zone,
  String Function(DateTime) format, {
  DateTime? other,
}) {
  final local = CalendarCalculator.local(instant, zone);
  final label = format(local);
  if (other == null ||
      local.timeZoneOffset ==
          CalendarCalculator.local(other, zone).timeZoneOffset) {
    return label;
  }
  return '$label ${_offset(local)}';
}

/// Include both dates for overnight moves, and offsets during a repeated hour.
String scheduleSpan(DateTime start, DateTime end, String zone) {
  final a = CalendarCalculator.local(start, zone);
  final b = CalendarCalculator.local(end, zone);
  String two(int value) => value.toString().padLeft(2, '0');
  String clock(DateTime value) {
    final seconds = value.second == 0 ? '' : ':${two(value.second)}';
    return '${two(value.hour)}:${two(value.minute)}$seconds ${_offset(value)}';
  }

  final date = TaskDeadline.dateKey(a);
  final endDate = TaskDeadline.dateKey(b);
  return '$date ${clock(a)} – ${date == endDate ? '' : '$endDate '}${clock(b)}';
}
