import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

final courseNow = DateTime.utc(2026, 12, 4, 12);

PlanningRecords courseDetailsFixture({
  String owner = 'alice',
  bool archived = false,
}) {
  DocumentMetadata meta(String id) => DocumentMetadata(id: id, ownerId: owner);
  TaskDocument task(
    String id, {
    String? course = 'course-a',
    DateTime? dueAt,
    String? dueDate,
    TaskStatus status = TaskStatus.toDo,
    bool archived = false,
    TaskMode mode = TaskMode.campus,
  }) => TaskDocument(
    metadata: meta(id),
    mode: mode,
    title: id,
    courseId: course,
    dueAt: dueAt,
    dueDate: dueDate,
    status: status,
    archived: archived,
  );
  CalendarDocument event(
    String id,
    CalendarSource? type,
    String? source,
    DateTime at, {
    TaskMode mode = TaskMode.campus,
  }) => CalendarDocument(
    metadata: meta(id),
    mode: mode,
    title: id,
    sourceType: type,
    sourceId: source,
    startsAt: at,
    endsAt: at.add(const Duration(hours: 1)),
    timeZone: 'UTC',
  );
  return PlanningRecords(
    ownerId: owner,
    timeZone: 'Africa/Cairo',
    courses: [
      CourseDocument(
        metadata: meta('course-a'),
        code: 'CS101',
        title: 'Computing',
        term: 'Fall',
        instructor: 'Dr. Ali',
        archived: archived,
      ),
      CourseDocument(
        metadata: meta('course-b'),
        code: 'CS101',
        title: 'Other term',
        term: 'Spring',
      ),
    ],
    tasks: [
      task('unscheduled'),
      task('future', dueAt: courseNow.add(const Duration(days: 20))),
      task('today', dueDate: '2026-12-04', status: TaskStatus.inProgress),
      task('overdue', dueAt: courseNow.subtract(const Duration(hours: 1))),
      task('completed', dueDate: '2026-12-03', status: TaskStatus.completed),
      task('other', course: 'course-b', dueDate: '2026-12-04'),
      task('standalone', course: null, dueDate: '2026-12-04'),
      task(
        'personal',
        course: null,
        mode: TaskMode.personal,
        dueDate: '2026-12-04',
      ),
      task('archived-task', archived: true, dueDate: '2026-12-04'),
    ],
    meetings: [
      MeetingDocument(
        metadata: meta('lecture'),
        courseId: 'course-a',
        title: 'Weekly lecture',
        meetingKind: MeetingKind.lecture,
        weekday: 5,
        startMinute: 11 * 60,
        endMinute: 13 * 60,
        timeZone: 'UTC',
        validFrom: '2026-12-01',
        validUntil: '2026-12-31',
      ),
      MeetingDocument(
        metadata: meta('other-lecture'),
        courseId: 'course-b',
        title: 'Other lecture',
        meetingKind: MeetingKind.lecture,
        weekday: 5,
        startMinute: 12 * 60,
        endMinute: 13 * 60,
        timeZone: 'UTC',
        validFrom: '2026-12-01',
        validUntil: '2026-12-31',
      ),
    ],
    calendar: [
      event(
        'lecture-override',
        CalendarSource.meeting,
        'lecture',
        courseNow.subtract(const Duration(hours: 1)),
      )
      // Keep the override ongoing at the test clock, matching the lecture.
      .withEnd(courseNow.add(const Duration(hours: 1))),
      event(
        'course-event',
        CalendarSource.course,
        'course-a',
        courseNow.add(const Duration(days: 1)),
      ),
      event(
        'assignment-event',
        CalendarSource.task,
        'today',
        courseNow.add(const Duration(hours: 2)),
      ),
      event('other-event', CalendarSource.course, 'course-b', courseNow),
      event('unlinked-event', null, null, courseNow),
      event('personal-event', null, null, courseNow, mode: TaskMode.personal),
      event('completed-event', CalendarSource.task, 'completed', courseNow),
      event(
        'expired-event',
        CalendarSource.course,
        'course-a',
        courseNow.subtract(const Duration(days: 1)),
      ),
      event(
        'later-event',
        CalendarSource.course,
        'course-a',
        courseNow.add(const Duration(days: 10)),
      ),
    ],
  );
}

extension on CalendarDocument {
  CalendarDocument withEnd(DateTime end) =>
      PlanningDocument.fromFields(metadata, kind, {...fields, 'endsAt': end})
          as CalendarDocument;
}
