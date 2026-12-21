import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

final examNow = DateTime.utc(2026, 12, 2, 10);

List<PlanningDocument> examFixture(String owner) {
  DocumentMetadata meta(String id) => DocumentMetadata(id: id, ownerId: owner);
  CourseDocument course(String id, String title, String term) => CourseDocument(
    metadata: meta(id),
    code: 'CS402',
    title: title,
    term: term,
  );
  final app = course('app', 'App Development', 'Fall');
  final systems = course('systems', 'Systems Design', 'Spring');
  CalendarDocument exam(
    String id,
    CourseDocument linked,
    DateTime start,
    String room,
  ) => CalendarDocument.exam(
    metadata: meta(id),
    course: linked,
    startsAt: start,
    timeZone: 'UTC',
    durationMinutes: 90,
    location: room,
  );
  return [
    UserDocument(
      metadata: meta(owner),
      displayName: 'Student',
      timeZone: 'Africa/Cairo',
      defaultModeSelected: true,
    ),
    app,
    systems,
    exam(
      'later',
      systems,
      examNow.add(const Duration(days: 10, hours: 2)),
      'Hall B',
    ),
    exam('next', app, examNow.add(const Duration(minutes: 75)), 'Hall A'),
    exam('ended', app, examNow.subtract(const Duration(minutes: 90)), 'Hall C'),
    CalendarDocument(
      metadata: meta('other'),
      mode: TaskMode.campus,
      title: 'Exam',
      sourceType: CalendarSource.course,
      sourceId: 'app',
      startsAt: examNow,
      endsAt: examNow.add(const Duration(hours: 2)),
      timeZone: 'UTC',
    ),
  ];
}
