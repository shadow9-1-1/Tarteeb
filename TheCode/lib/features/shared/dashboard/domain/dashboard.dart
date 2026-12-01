import 'package:timezone/timezone.dart' as tz;

import '../../planning/domain/planning_document.dart';
import '../../settings/domain/profile_preferences.dart';
import '../../tasks/domain/task_mode.dart';
import '../../tasks/domain/task.dart';

class DashboardRecords {
  DashboardRecords({
    required this.ownerId,
    required this.timeZone,
    List<TaskDocument> tasks = const [],
    List<CourseDocument> courses = const [],
    List<MeetingDocument> meetings = const [],
    List<HabitDocument> habits = const [],
    List<FocusDocument> focus = const [],
    List<CalendarDocument> calendar = const [],
  }) : tasks = List.unmodifiable(tasks),
       courses = List.unmodifiable(courses),
       meetings = List.unmodifiable(meetings),
       habits = List.unmodifiable(habits),
       focus = List.unmodifiable(focus),
       calendar = List.unmodifiable(calendar) {
    final keys = <String>{};
    for (final record in <PlanningDocument>[
      ...tasks,
      ...courses,
      ...meetings,
      ...habits,
      ...focus,
      ...calendar,
    ]) {
      if (record.metadata.ownerId != ownerId ||
          !keys.add('${record.kind.name}/${record.metadata.id}')) {
        throw const FormatException(
          'Invalid dashboard ownership or duplicate record.',
        );
      }
    }
    if (!ProfilePreferences.validTimeZone(timeZone)) {
      throw const FormatException('Invalid dashboard time zone.');
    }
  }
  final String ownerId, timeZone;
  final List<TaskDocument> tasks;
  final List<CourseDocument> courses;
  final List<MeetingDocument> meetings;
  final List<HabitDocument> habits;
  final List<FocusDocument> focus;
  final List<CalendarDocument> calendar;
}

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
  static String dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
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
    final activities = <UpcomingActivity>[];
    int overdue = 0, dueToday = 0, classes = 0, habitsToday = 0;
    bool inWindow(DateTime start, DateTime? finish) =>
        start.isBefore(end) &&
        (finish == null ? !start.isBefore(now) : finish.isAfter(now));
    for (final task in open) {
      if (task.dueAt != null) {
        if (task.dueAt!.isBefore(now)) overdue++;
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
        if (task.dueDate!.compareTo(todayKey) < 0) overdue++;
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
        for (final date in _dates(now, end, meeting.timeZone)) {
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
        if (dateKey(habitToday).compareTo(habit.startDate) >= 0 &&
            habit.weekdays.contains(habitToday.weekday)) {
          habitsToday++;
        }
        if (habit.reminderMinute == null) continue;
        for (final date in _dates(now, end, habit.timeZone)) {
          if (dateKey(date).compareTo(habit.startDate) < 0 ||
              !habit.weekdays.contains(date.weekday)) {
            continue;
          }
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
        CalendarSource.task => open.any((t) => t.metadata.id == event.sourceId),
        CalendarSource.course => activeCourses.contains(event.sourceId),
        CalendarSource.meeting =>
          mode == TaskMode.campus &&
              records.meetings.any(
                (m) =>
                    !m.archived &&
                    m.metadata.id == event.sourceId &&
                    activeCourses.contains(m.courseId),
              ),
        CalendarSource.habit =>
          mode == TaskMode.personal &&
              records.habits.any(
                (h) => !h.archived && h.metadata.id == event.sourceId,
              ),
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
          detail: event.notes,
          courseId: switch (event.sourceType) {
            CalendarSource.course => event.sourceId,
            CalendarSource.task =>
              open.firstWhere((t) => t.metadata.id == event.sourceId).courseId,
            CalendarSource.meeting =>
              records.meetings
                  .firstWhere((m) => m.metadata.id == event.sourceId)
                  .courseId,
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
      yield tz.TZDateTime(first.location, day.year, day.month, day.day);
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
