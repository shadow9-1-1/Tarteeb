import '../../shared/dashboard/domain/dashboard.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import '../../shared/tasks/domain/task_deadline.dart';
import '../../shared/tasks/domain/task_mode.dart';

/// All active linked assignments, independently of the upcoming event window.
class CourseDetail {
  CourseDetail({
    required this.course,
    required this.now,
    required this.timeZone,
    required List<TaskDocument> assignments,
    required List<UpcomingActivity> events,
  }) : assignments = List.unmodifiable(assignments),
       events = List.unmodifiable(events);

  final CourseDocument course;
  final DateTime now;
  final String timeZone;
  final List<TaskDocument> assignments;
  final List<UpcomingActivity> events;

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
    String? dueDay(TaskDocument task) =>
        task.dueDate ??
        (task.dueAt == null
            ? null
            : DashboardCalculator.dateKey(
                DashboardCalculator.local(task.dueAt!, zone),
              ));
    assignments.sort((a, b) {
      final left = dueDay(a), right = dueDay(b);
      if (left == null && right != null) return 1;
      if (left != null && right == null) return -1;
      var order = left == null ? 0 : left.compareTo(right!);
      if (order == 0 && left != null) {
        // A date-only deadline remains due throughout its local calendar day.
        order = a.dueAt == null
            ? (b.dueAt == null ? 0 : 1)
            : b.dueAt == null
            ? -1
            : a.dueAt!.compareTo(b.dueAt!);
      }
      return order == 0 ? a.metadata.id.compareTo(b.metadata.id) : order;
    });
    final meetings = records.meetings
        .where((m) => !m.archived && m.courseId == id)
        .toList();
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
    final scoped = PlanningRecords(
      ownerId: records.ownerId,
      timeZone: zone,
      courses: [course],
      tasks: assignments,
      meetings: meetings,
      calendar: calendar,
    );
    return CourseDetail(
      course: course,
      now: now.toUtc(),
      timeZone: zone,
      assignments: assignments,
      events: course.archived
          ? []
          : DashboardCalculator.compute(scoped, TaskMode.campus, now).upcoming,
    );
  }
}
