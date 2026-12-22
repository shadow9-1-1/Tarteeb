import 'package:timezone/timezone.dart' as tz;

import '../../shared/calendar/domain/schedule_conflict.dart';
import '../../shared/dashboard/domain/dashboard.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_deadline.dart';
import '../../shared/tasks/domain/task_mode.dart';
import 'personal_schedule.dart';

/// A scheduled action, not a fabricated habit completion or streak.
class PersonalHabitAction {
  const PersonalHabitAction(this.habit, this.date, this.reminderAt);
  final HabitDocument habit;
  final String date;
  final DateTime? reminderAt;
}

class PersonalDay {
  PersonalDay({
    required this.summary,
    required this.conflicts,
    required List<TaskDocument> tasks,
    required List<TaskDocument> overdue,
    required List<CalendarDocument> events,
    required List<PersonalHabitAction> habits,
  }) : tasks = List.unmodifiable(tasks),
       overdue = List.unmodifiable(overdue),
       events = List.unmodifiable(events),
       habits = List.unmodifiable(habits);

  final ModeDashboard summary;
  final List<ScheduleConflict> conflicts;
  final List<TaskDocument> tasks, overdue;
  final List<CalendarDocument> events;
  final List<PersonalHabitAction> habits;
  int get completedToday =>
      tasks.where((task) => task.status == TaskStatus.completed).length;
  String get date => DashboardCalculator.dateKey(
    DashboardCalculator.local(summary.now, summary.timeZone),
  );
}

abstract final class PersonalDayCalculator {
  /// The profile calendar day is a half-open interval, including elapsed events
  /// and completed tasks. Habit weekdays use the habit's own calendar/zone.
  /// No daily snapshots or completion flags are written by this projection.
  static PersonalDay compute(
    PlanningRecords records,
    DateTime now, {
    String? timeZone,
  }) {
    final zone = timeZone ?? records.timeZone;
    final today = DashboardCalculator.local(now, zone);
    final key = DashboardCalculator.dateKey(today);
    final start = tz.TZDateTime(
      today.location,
      today.year,
      today.month,
      today.day,
    );
    final end = tz.TZDateTime(
      today.location,
      today.year,
      today.month,
      today.day + 1,
    );
    bool overlaps(DateTime at, DateTime? until) =>
        at.isBefore(end) &&
        (until == null ? !at.isBefore(start) : until.isAfter(start));
    final activeTasks = {
      for (final task in records.tasks)
        if (task.mode == TaskMode.personal && !task.archived)
          task.metadata.id: task,
    };
    final activeHabits = {
      for (final habit in records.habits)
        if (habit.mode == TaskMode.personal && !habit.archived)
          habit.metadata.id: habit,
    };
    final events =
        records.calendar.where((event) {
          if (event.mode != TaskMode.personal ||
              event.archived ||
              !overlaps(event.startsAt, event.endsAt)) {
            return false;
          }
          return switch (event.sourceType) {
            null => true,
            CalendarSource.task => activeTasks.containsKey(event.sourceId),
            CalendarSource.habit => activeHabits.containsKey(event.sourceId),
            CalendarSource.course || CalendarSource.meeting => false,
          };
        }).toList()..sort((a, b) {
          final order = a.startsAt.compareTo(b.startsAt);
          return order != 0 ? order : a.metadata.id.compareTo(b.metadata.id);
        });
    final scheduledTaskIds = events
        .where((event) => event.sourceType == CalendarSource.task)
        .map((event) => event.sourceId)
        .toSet();
    final tasks = activeTasks.values
        .where(
          (task) =>
              task.dueDate == key ||
              (task.dueAt != null && overlaps(task.dueAt!, null)) ||
              (task.startsAt != null &&
                  overlaps(task.startsAt!, task.endsAt)) ||
              scheduledTaskIds.contains(task.metadata.id),
        )
        .toList();
    int taskOrder(TaskDocument a, TaskDocument b) {
      final complete = (a.status == TaskStatus.completed ? 1 : 0).compareTo(
        b.status == TaskStatus.completed ? 1 : 0,
      );
      if (complete != 0) return complete;
      final aTime = a.dueAt ?? a.startsAt;
      final bTime = b.dueAt ?? b.startsAt;
      final order =
          (a.dueDate ?? (aTime == null ? '' : aTime.toIso8601String()))
              .compareTo(
                b.dueDate ?? (bTime == null ? '' : bTime.toIso8601String()),
              );
      return order != 0 ? order : a.metadata.id.compareTo(b.metadata.id);
    }

    tasks.sort(taskOrder);
    final todayIds = tasks.map((task) => task.metadata.id).toSet();
    final overdue =
        activeTasks.values
            .where(
              (task) =>
                  !todayIds.contains(task.metadata.id) &&
                  TaskDeadline.isOverdue(
                    task.toDomain(),
                    now: now,
                    today: today,
                  ),
            )
            .toList()
          ..sort(taskOrder);
    final habits = <PersonalHabitAction>[];
    for (final habit in activeHabits.values) {
      final day = DashboardCalculator.local(now, habit.timeZone);
      final date = DashboardCalculator.dateKey(day);
      if (date.compareTo(habit.startDate) < 0 ||
          !habit.weekdays.contains(day.weekday)) {
        continue;
      }
      final minute = habit.reminderMinute;
      DateTime? reminder;
      if (minute != null) {
        final wall = tz.TZDateTime(
          day.location,
          day.year,
          day.month,
          day.day,
          minute ~/ 60,
          minute % 60,
        );
        // Keep the action on DST gap days, but do not invent a reminder time.
        if (wall.hour * 60 + wall.minute == minute && wall.day == day.day) {
          reminder = wall;
        }
      }
      habits.add(PersonalHabitAction(habit, date, reminder));
    }
    habits.sort((a, b) {
      final order = (a.habit.reminderMinute ?? -1).compareTo(
        b.habit.reminderMinute ?? -1,
      );
      return order != 0
          ? order
          : a.habit.metadata.id.compareTo(b.habit.metadata.id);
    });
    return PersonalDay(
      conflicts: PersonalSchedule.fromRecords(records).between(start, end),
      summary: DashboardCalculator.compute(
        records,
        TaskMode.personal,
        now,
        timeZone: zone,
      ),
      tasks: tasks,
      overdue: overdue,
      events: events,
      habits: habits,
    );
  }
}
