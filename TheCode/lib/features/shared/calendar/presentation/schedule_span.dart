import '../../tasks/domain/task_deadline.dart';
import '../domain/calendar.dart';

/// Include both dates for overnight moves, and offsets during a repeated hour.
String scheduleSpan(DateTime start, DateTime end, String zone) {
  final a = CalendarCalculator.local(start, zone);
  final b = CalendarCalculator.local(end, zone);
  String two(int value) => value.toString().padLeft(2, '0');
  String clock(DateTime value) {
    final seconds = value.second == 0 ? '' : ':${two(value.second)}';
    final offset = value.timeZoneOffset.inMinutes;
    return '${two(value.hour)}:${two(value.minute)}$seconds UTC${offset < 0 ? '-' : '+'}${two(offset.abs() ~/ 60)}:${two(offset.abs() % 60)}';
  }

  final date = TaskDeadline.dateKey(a);
  final endDate = TaskDeadline.dateKey(b);
  return '$date ${clock(a)} – ${date == endDate ? '' : '$endDate '}${clock(b)}';
}
