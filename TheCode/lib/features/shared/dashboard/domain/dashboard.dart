import '../../planning/domain/planning_records.dart';

import 'package:timezone/timezone.dart' as tz;

import '../../planning/domain/planning_document.dart';
import '../../settings/domain/profile_preferences.dart';
import '../../tasks/domain/task_mode.dart';
import '../../tasks/domain/task.dart';
import '../../tasks/domain/task_deadline.dart';

typedef DashboardRecords = PlanningRecords;

enum ActivityKind { task, meeting, habit, calendar }

class UpcomingActivity {
  const UpcomingActivity({
    required this.id,
    required this.kind,
    required this.title,
    required this.at,
    this.until,
    this.allDay = false,
    this.detail = '',
    this.courseId,
    this.sourceKind,
    this.sourceId,
  });
  final String id, title, detail;
  final ActivityKind kind;
  final DateTime at;
  final DateTime? until;
  final bool allDay;
  final String? courseId, sourceId;
  final ActivityKind? sourceKind;
  String get identity =>
      '${(sourceKind ?? kind).name}/${sourceKind == null ? id : sourceId}/${at.toUtc().microsecondsSinceEpoch}';
}

class ModeDashboard {
  ModeDashboard({
    required this.mode,
    required this.now,
    required this.timeZone,
    required this.openTasks,
    required this.completedTasks,
    required this.overdueTasks,
    required this.dueToday,
    required this.classes,
    required this.habitsToday,
    required this.focusMinutes,
    required List<CourseDocument> courses,
    required List<UpcomingActivity> upcoming,
  }) : courses = List.unmodifiable(courses),
       upcoming = List.unmodifiable(upcoming);
  final TaskMode mode;
  final DateTime now;
  final String timeZone;
  final int openTasks,
      completedTasks,
      overdueTasks,
      dueToday,
      classes,
      habitsToday,
      focusMinutes;
  final List<CourseDocument> courses;
  final List<UpcomingActivity> upcoming;
}

abstract final class DashboardCalculator {
  static String dateKey(DateTime date) => TaskDeadline.dateKey(date);
  static tz.TZDateTime local(DateTime instant, String zone) {
    if (!ProfilePreferences.validTimeZone(zone)) {
      throw const FormatException('Invalid time zone.');
    }
    return tz.TZDateTime.from(instant.toUtc(), tz.getLocation(zone));
  }

  /// Seven local calendar days, excluding completed/archived records. No writes.
  static ModeDashboard compute(
    DashboardRecords records,
    TaskMode mode,
    DateTime now, {
    String? timeZone,
  }) {
    final zoneName = timeZone ?? records.timeZone;
    final today = local(now, zoneName);
    final zone = today.location;
    final todayKey = dateKey(today);
    final end = tz.TZDateTime(zone, today.year, today.month, today.day + 7);
    final tasks = records.tasks
        .where((t) => t.mode == mode && !t.archived)
        .map((t) => t.onDay(todayKey))
        .toList();
    final open = tasks.where((t) => t.status != TaskStatus.completed).toList();
    final courses = mode == TaskMode.campus
        ? records.courses.where((c) => !c.archived).toList()
        : <CourseDocument>[];
    courses.sort((a, b) {
      final order = a.code.compareTo(b.code);
      return order == 0 ? a.metadata.id.compareTo(b.metadata.id) : order;
    });
    final activeCourses = courses.map((c) => c.metadata.id).toSet();
    final openById = {for (final task in open) task.metadata.id: task};
    final meetingsById = {
      for (final meeting in records.meetings)
        if (!meeting.archived && activeCourses.contains(meeting.courseId))
          meeting.metadata.id: meeting,
    };
    final habitIds = {
      for (final habit in records.habits)
        if (!habit.archived) habit.metadata.id,
    };
    final datesByZone = <String, List<tz.TZDateTime>>{};
    List<tz.TZDateTime> dates(String zone) =>
        datesByZone.putIfAbsent(zone, () => _dates(now, end, zone).toList());
    final activities = <UpcomingActivity>[];
    int overdue = 0, dueToday = 0, classes = 0, habitsToday = 0;
    bool inWindow(DateTime start, DateTime? finish) =>
        start.isBefore(end) &&
        (finish == null ? !start.isBefore(now) : finish.isAfter(now));
    for (final task in tasks) {
      if (task.repeat case final rule?) {
        final from = DateTime.utc(today.year, today.month, today.day);
        for (final key in rule.schedule.between(
          from,
          from.add(const Duration(days: 7)),
        )) {
          if (rule.completed.contains(key)) continue;
          final date = LocalRepeat.parse(key);
          final at = tz.TZDateTime(zone, date.year, date.month, date.day);
          if (dateKey(at) != key) continue;
          if (key == todayKey) dueToday++;
          activities.add(
            UpcomingActivity(
              id: task.metadata.id,
              kind: ActivityKind.task,
              title: task.title,
              at: at,
              allDay: true,
              detail: '${rule.frequency.label} deadline',
            ),
          );
        }
        if (TaskDeadline.isOverdue(task.toDomain(), now: now, today: today)) {
          overdue++;
        }
        continue;
      }
      if (task.status == TaskStatus.completed) continue;
      if (TaskDeadline.isOverdue(task.toDomain(), now: now, today: today)) {
        overdue++;
      }
      if (task.dueAt != null) {
        if (dateKey(local(task.dueAt!, zoneName)) == todayKey) dueToday++;
        if (inWindow(task.dueAt!, null)) {
          activities.add(
            UpcomingActivity(
              id: task.metadata.id,
              kind: ActivityKind.task,
              title: task.title,
              at: task.dueAt!,
              detail: 'Task deadline',
              courseId: task.courseId,
            ),
          );
        }
      } else if (task.dueDate != null) {
        if (task.dueDate == todayKey) dueToday++;
        final date = DateTime.parse(task.dueDate!);
        final at = tz.TZDateTime(zone, date.year, date.month, date.day);
        if (task.dueDate!.compareTo(todayKey) >= 0 && at.isBefore(end)) {
          activities.add(
            UpcomingActivity(
              id: task.metadata.id,
              kind: ActivityKind.task,
              title: task.title,
              at: at,
              allDay: true,
              detail: 'Task deadline',
              courseId: task.courseId,
            ),
          );
        }
      } else if (task.startsAt != null &&
          inWindow(task.startsAt!, task.endsAt)) {
        activities.add(
          UpcomingActivity(
            id: task.metadata.id,
            kind: ActivityKind.task,
            title: task.title,
            at: task.startsAt!,
            until: task.endsAt,
            detail: 'Scheduled task',
            courseId: task.courseId,
          ),
        );
      }
    }
    if (mode == TaskMode.campus) {
      for (final meeting in records.meetings.where(
        (m) => !m.archived && activeCourses.contains(m.courseId),
      )) {
        for (final date in dates(meeting.timeZone)) {
          final key = dateKey(date);
          if (date.weekday != meeting.weekday ||
              key.compareTo(meeting.validFrom) < 0 ||
              key.compareTo(meeting.validUntil) > 0) {
            continue;
          }
          final at = _wallTime(date, meeting.startMinute);
          final until = _wallTime(date, meeting.endMinute);
          // Nonexistent wall times at a daylight-saving gap are skipped.
          if (at == null ||
              until == null ||
              !until.isAfter(at) ||
              !inWindow(at, until)) {
            continue;
          }
          classes++;
          activities.add(
            UpcomingActivity(
              id: meeting.metadata.id,
              kind: ActivityKind.meeting,
              title: meeting.title,
              at: at,
              until: until,
              courseId: meeting.courseId,
              detail: meeting.room,
            ),
          );
        }
      }
    } else {
      for (final habit in records.habits.where((h) => !h.archived)) {
        final habitToday = local(now, habit.timeZone);
        if (habit.schedule.includes(dateKey(habitToday))) {
          habitsToday++;
        }
        if (habit.reminderMinute == null) continue;
        for (final date in dates(habit.timeZone)) {
          if (!habit.schedule.includes(dateKey(date))) continue;
          final at = _wallTime(date, habit.reminderMinute!);
          if (at != null && inWindow(at, null)) {
            activities.add(
              UpcomingActivity(
                id: habit.metadata.id,
                kind: ActivityKind.habit,
                title: habit.title,
                at: at,
                detail: 'Habit reminder',
              ),
            );
          }
        }
      }
    }
    // Prefer an explicit calendar entry over the same linked occurrence.
    for (final event in records.calendar.where(
      (c) => c.mode == mode && !c.archived,
    )) {
      if (!inWindow(event.startsAt, event.endsAt)) continue;
      final sourceActive = switch (event.sourceType) {
        CalendarSource.task => openById.containsKey(event.sourceId),
        CalendarSource.course => activeCourses.contains(event.sourceId),
        CalendarSource.meeting =>
          mode == TaskMode.campus && meetingsById.containsKey(event.sourceId),
        CalendarSource.habit =>
          mode == TaskMode.personal && habitIds.contains(event.sourceId),
        null => true,
      };
      if (!sourceActive) continue;
      activities.add(
        UpcomingActivity(
          id: event.metadata.id,
          kind: ActivityKind.calendar,
          title: event.title,
          at: event.startsAt,
          until: event.endsAt,
          detail: event.location ?? event.notes,
          courseId: switch (event.sourceType) {
            CalendarSource.course => event.sourceId,
            CalendarSource.task => openById[event.sourceId]!.courseId,
            CalendarSource.meeting => meetingsById[event.sourceId]!.courseId,
            _ => null,
          },
          sourceKind: switch (event.sourceType) {
            CalendarSource.task => ActivityKind.task,
            CalendarSource.meeting => ActivityKind.meeting,
            CalendarSource.habit => ActivityKind.habit,
            _ => null,
          },
          sourceId: event.sourceId,
        ),
      );
    }
    final unique = <String, UpcomingActivity>{};
    for (final activity in activities) {
      unique[activity.identity] = activity;
    }
    final upcoming = unique.values.toList()
      ..sort((a, b) {
        final order = a.at.compareTo(b.at);
        return order == 0 ? a.identity.compareTo(b.identity) : order;
      });
    final seconds = records.focus
        .where(
          (f) =>
              f.mode == mode &&
              !f.archived &&
              !f.endedAt.isAfter(now) &&
              dateKey(local(f.endedAt, zoneName)) == todayKey,
        )
        .fold<int>(0, (total, f) => total + f.durationSeconds);
    return ModeDashboard(
      mode: mode,
      now: now.toUtc(),
      timeZone: zoneName,
      openTasks: open.length,
      completedTasks: tasks.length - open.length,
      overdueTasks: overdue,
      dueToday: dueToday,
      classes: classes,
      habitsToday: habitsToday,
      focusMinutes: seconds ~/ 60,
      courses: courses,
      upcoming: upcoming,
    );
  }

  static Iterable<tz.TZDateTime> _dates(
    DateTime now,
    DateTime end,
    String zone,
  ) sync* {
    final first = local(now, zone), last = local(end, zone);
    var day = DateTime.utc(first.year, first.month, first.day);
    final stop = DateTime.utc(last.year, last.month, last.day);
    while (!day.isAfter(stop)) {
      final wall = tz.TZDateTime(first.location, day.year, day.month, day.day);
      if (wall.day == day.day) yield wall;
      day = day.add(const Duration(days: 1));
    }
  }

  static tz.TZDateTime? _wallTime(tz.TZDateTime date, int minute) {
    final target = DateTime.utc(
      date.year,
      date.month,
      date.day,
    ).add(Duration(minutes: minute));
    final value = tz.TZDateTime(
      date.location,
      target.year,
      target.month,
      target.day,
      target.hour,
      target.minute,
    );
    return value.year == target.year &&
            value.month == target.month &&
            value.day == target.day &&
            value.hour == target.hour &&
            value.minute == target.minute
        ? value
        : null;
  }
}
