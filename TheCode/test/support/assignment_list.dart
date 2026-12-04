import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import 'planning_store.dart';

ControlledPlanningStore assignmentListStore([String owner = 'alice']) {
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
        metadata: meta('alpha'),
        code: 'CS101',
        title: 'Computing',
        term: 'Fall',
      ),
      CourseDocument(
        metadata: meta('beta'),
        code: 'CS101',
        title: 'Computing',
        term: 'Spring',
        archived: true,
      ),
      CourseDocument(
        metadata: meta('gamma'),
        code: 'MA101',
        title: 'Algebra',
        term: 'Fall',
      ),
      TaskDocument(
        metadata: meta('later'),
        mode: TaskMode.campus,
        title: 'Later assignment',
        courseId: 'alpha',
        dueDate: '2027-01-03',
      ),
      TaskDocument(
        metadata: meta('early'),
        mode: TaskMode.campus,
        title: 'Early assignment',
        courseId: 'gamma',
        dueDate: '2027-01-01',
        status: TaskStatus.completed,
      ),
      TaskDocument(
        metadata: meta('middle'),
        mode: TaskMode.campus,
        title: 'Middle assignment',
        courseId: 'beta',
        dueDate: '2027-01-02',
      ),
      TaskDocument(
        metadata: meta('undated'),
        mode: TaskMode.campus,
        title: 'Undated assignment',
        courseId: 'alpha',
      ),
      TaskDocument(
        metadata: meta('generic'),
        mode: TaskMode.campus,
        title: 'Generic task',
      ),
      TaskDocument(
        metadata: meta('personal'),
        mode: TaskMode.personal,
        title: 'Personal task',
      ),
      TaskDocument(
        metadata: meta('archived'),
        mode: TaskMode.campus,
        title: 'Archived assignment',
        courseId: 'alpha',
        archived: true,
      ),
    ]);
  return store;
}
