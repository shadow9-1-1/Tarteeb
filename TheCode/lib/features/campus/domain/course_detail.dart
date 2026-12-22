import '../../shared/dashboard/domain/dashboard.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/tasks/domain/task_deadline.dart';
import '../../shared/tasks/domain/task_mode.dart';
import 'assignment_order.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/reminders/domain/reminder.dart';

class StudySession {
  const StudySession(this.plan, this.focusedSeconds);
  final CalendarDocument plan;
  final int focusedSeconds;
  int get actualMinutes => focusedSeconds ~/ 60;
}

/// All active linked assignments, independently of the upcoming event window.
class CourseDetail {
  CourseDetail({
    required this.course,
    required this.now,
    required this.timeZone,
    required List<TaskDocument> assignments,
    required List<MeetingDocument> meetings,
    List<CalendarDocument> exams = const [],
    List<StudySession> studySessions = const [],
    required List<UpcomingActivity> events,
    Map<String, ReminderTarget> eventReminders = const {},
  }) : assignments = List.unmodifiable(assignments),
       meetings = List.unmodifiable(meetings),
       exams = List.unmodifiable(exams),
       studySessions = List.unmodifiable(studySessions),
       events = List.unmodifiable(events),
       eventReminders = Map.unmodifiable(eventReminders);

  final CourseDocument course;
  final DateTime now;
  final String timeZone;
  final List<TaskDocument> assignments;
  final List<MeetingDocument> meetings;
  final List<CalendarDocument> exams;
  final List<StudySession> studySessions;
  final List<UpcomingActivity> events;
  final Map<String, ReminderTarget> eventReminders;

  bool isOverdue(TaskDocument task) => TaskDeadline.isOverdue(
    task.toDomain(),
    now: now,
    today: DashboardCalculator.local(now, timeZone),
  );
}

abstract final class CourseDetailCalculator {
  static CourseDetail? compute(
    PlanningRecords records,
    String id,
    DateTime now, {
    String? timeZone,
  }) {
    final matches = records.courses.where((c) => c.metadata.id == id);
    if (matches.isEmpty) return null;
    final course = matches.single;
    final zone = timeZone ?? records.timeZone;
    final assignments = records.tasks
        .where(
          (task) =>
              task.mode == TaskMode.campus &&
              !task.archived &&
              task.courseId == id,
        )
        .toList();
    assignments.sort((a, b) {
      final order = compareAssignmentDeadlines(a, b, zone);
      return order == 0 ? a.metadata.id.compareTo(b.metadata.id) : order;
    });
    final meetings = records.meetings
        .where((m) => !m.archived && m.courseId == id)
        .toList();
    meetings.sort((a, b) {
      final day = a.weekday.compareTo(b.weekday);
      if (day != 0) return day;
      final start = a.startMinute.compareTo(b.startMinute);
      return start != 0 ? start : a.metadata.id.compareTo(b.metadata.id);
    });
    final taskIds = assignments.map((t) => t.metadata.id).toSet();
    final meetingIds = meetings.map((m) => m.metadata.id).toSet();
    final calendar = records.calendar
        .where(
          (event) =>
              event.mode == TaskMode.campus &&
              !event.archived &&
              switch (event.sourceType) {
                CalendarSource.course => event.sourceId == id,
                CalendarSource.task => taskIds.contains(event.sourceId),
                CalendarSource.meeting => meetingIds.contains(event.sourceId),
                _ => false,
              },
        )
        .toList();
    // Keep course plans outside the dashboard's seven-day window.
    final plans =
        calendar
            .where((e) => (e.isExam || e.isStudySession) && !course.archived)
            .toList()
          ..sort((a, b) {
            final order = a.startsAt.compareTo(b.startsAt);
            return order != 0 ? order : a.metadata.id.compareTo(b.metadata.id);
          });
    final seconds = <String, int>{};
    for (final run in records.focus) {
      final planId = run.studySessionId;
      if (planId != null &&
          !run.archived &&
          run.mode == TaskMode.campus &&
          run.courseId == id) {
        seconds[planId] = (seconds[planId] ?? 0) + run.durationSeconds;
      }
    }
    final scoped = PlanningRecords(
      ownerId: records.ownerId,
      timeZone: zone,
      courses: [course],
      tasks: assignments,
      meetings: meetings,
      calendar: calendar,
    );
    final events = course.archived
        ? <UpcomingActivity>[]
        : DashboardCalculator.compute(scoped, TaskMode.campus, now).upcoming;
    final reminderTargets = <String, ReminderTarget>{};
    for (final event in events) {
      if (!event.at.isAfter(now) || event.kind == ActivityKind.task) continue;
      String? occurrence;
      if (event.kind == ActivityKind.meeting) {
        final meeting = meetings
            .where((m) => m.metadata.id == event.id)
            .firstOrNull;
        if (meeting == null) continue;
        occurrence = DashboardCalculator.dateKey(
          DashboardCalculator.local(event.at, meeting.timeZone),
        );
      }
      final source = ReminderSource(
        mode: TaskMode.campus,
        kind: event.kind == ActivityKind.meeting
            ? CalendarEntryKind.meeting
            : CalendarEntryKind.calendar,
        id: event.id,
        occurrenceDate: occurrence,
      );
      final target = ReminderTargets.resolve(source, scoped);
      if (target != null) reminderTargets[event.identity] = target;
    }
    return CourseDetail(
      course: course,
      now: now.toUtc(),
      timeZone: zone,
      assignments: assignments,
      meetings: meetings,
      exams: plans.where((e) => e.isExam).toList(),
      studySessions: [
        for (final plan in plans)
          if (plan.isStudySession)
            StudySession(plan, seconds[plan.metadata.id] ?? 0),
      ],
      events: events,
      eventReminders: reminderTargets,
    );
  }
}
