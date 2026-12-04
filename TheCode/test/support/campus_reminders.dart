import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import 'planning_store.dart';

final campusReminderNow = DateTime.utc(2026, 12, 7, 10);
ControlledPlanningStore campusReminderStore([String owner = 'alice']) {
  final store = ControlledPlanningStore(owner);
  DocumentMetadata meta(String id) => DocumentMetadata(id: id, ownerId: owner);
  store.records
    ..clear()
    ..addAll([
      UserDocument(
        metadata: meta(owner),
        displayName: owner,
        timeZone: 'Africa/Cairo',
      ),
      CourseDocument(
        metadata: meta('course'),
        code: 'CS101',
        title: 'Computing',
        term: 'Fall',
      ),
      TaskDocument(
        metadata: meta('assignment'),
        mode: TaskMode.campus,
        title: 'Course report',
        courseId: 'course',
        dueDate: '2026-12-08',
      ),
      TaskDocument(
        metadata: meta('completed'),
        mode: TaskMode.campus,
        title: 'Completed work',
        courseId: 'course',
        dueDate: '2026-12-09',
        status: TaskStatus.completed,
      ),
      TaskDocument(
        metadata: meta('generic'),
        mode: TaskMode.campus,
        title: 'Generic task',
        dueDate: '2026-12-08',
      ),
      TaskDocument(
        metadata: meta('personal'),
        mode: TaskMode.personal,
        title: 'Personal task',
        dueDate: '2026-12-08',
      ),
      CalendarDocument(
        metadata: meta('exam'),
        mode: TaskMode.campus,
        title: 'Computing exam',
        sourceType: CalendarSource.course,
        sourceId: 'course',
        startsAt: DateTime.utc(2026, 12, 9, 12),
        endsAt: DateTime.utc(2026, 12, 9, 14),
        timeZone: 'Africa/Cairo',
      ),
      CalendarDocument(
        metadata: meta('unlinked'),
        mode: TaskMode.campus,
        title: 'Unlinked event',
        startsAt: DateTime.utc(2026, 12, 9, 12),
        endsAt: DateTime.utc(2026, 12, 9, 14),
        timeZone: 'UTC',
      ),
      MeetingDocument(
        metadata: meta('class'),
        courseId: 'course',
        title: 'Computing lecture',
        meetingKind: MeetingKind.lecture,
        weekday: 2,
        startMinute: 14 * 60,
        endMinute: 15 * 60,
        timeZone: 'Africa/Cairo',
        validFrom: '2026-12-01',
        validUntil: '2026-12-31',
      ),
    ]);
  return store;
}

void patchCampusRecord(
  ControlledPlanningStore store,
  DocumentKind kind,
  String id,
  Map<String, Object?> fields,
) {
  final original = store.records.singleWhere(
    (r) => r.kind == kind && r.metadata.id == id,
  );
  store.records
    ..remove(original)
    ..add(
      PlanningDocument.fromFields(original.metadata, kind, {
        ...original.fields,
        ...fields,
      }),
    );
}
