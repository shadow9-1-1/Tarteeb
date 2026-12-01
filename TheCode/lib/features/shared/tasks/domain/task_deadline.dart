import 'task.dart';

/// Overdue is a read-only projection, never a persisted status transition.
abstract final class TaskDeadline {
  static String dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  /// [today] carries the calendar date in the owner's time zone (device-local
  /// for the offline demo). A date-only task is not late during its due day.
  static bool isOverdue(
    Task task, {
    required DateTime now,
    required DateTime today,
  }) {
    if (task.isCompleted) return false;
    if (task.dueAt != null) return task.dueAt!.isBefore(now);
    return task.dueDate != null && task.dueDate!.compareTo(dateKey(today)) < 0;
  }
}
