import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/campus/domain/course_detail.dart';
import 'package:tarteeb/features/campus/domain/course_metrics.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/course_details.dart';
import '../../support/planning_store.dart';

void main() {
  final data = courseDetailsFixture();
  DocumentMetadata meta(String id) =>
      DocumentMetadata(id: id, ownerId: data.ownerId);
  FocusDocument run(
    String id, {
    String? course,
    String? task,
    String? plan,
    int seconds = 35,
    bool archived = false,
    TaskMode mode = TaskMode.campus,
  }) => FocusDocument(
    metadata: meta(id),
    mode: mode,
    courseId: course,
    taskId: task,
    studySessionId: plan,
    startedAt: courseNow.subtract(const Duration(days: 90, minutes: 10)),
    endedAt: courseNow.subtract(const Duration(days: 90)),
    durationSeconds: seconds,
    archived: archived,
  );
  PlanningRecords records(List<FocusDocument> focus) => PlanningRecords(
    ownerId: data.ownerId,
    timeZone: data.timeZone,
    courses: data.courses,
    tasks: data.tasks,
    calendar: [
      ...data.calendar,
      CalendarDocument.studySession(
        metadata: meta('plan'),
        course: data.courses.first,
        startsAt: courseNow,
        durationMinutes: 90,
        timeZone: data.timeZone,
      ),
    ],
    focus: focus,
  );

  test('uses completed status across all active assignments, independent of deadlines and term labels', () {
    final metrics = CourseMetrics.calculate(records([]), 'course-a');
    expect(metrics.total, 5);
    expect(metrics.completed, 1);
    expect(metrics.remaining, 4);
    expect(metrics.completion, 0.2);
    expect(metrics.studySeconds, 0);
    expect(metrics.focusRuns, 0);
    final other = CourseMetrics.calculate(records([]), 'course-b');
    expect(other.total, 1);
    expect(other.completion, 0);
  });

  test('direct focus counts without assignments or scheduled sessions', () {
    final metrics = CourseMetrics.calculate(
      PlanningRecords(
        ownerId: 'alice',
        timeZone: 'UTC',
        courses: data.courses,
        focus: [run('direct', course: 'course-a', seconds: 125)],
      ),
      'course-a',
    );
    expect(metrics.studyMinutes, 2);
    expect(metrics.studySeconds, 125);
    expect(metrics.completion, isNull);
    expect(metrics.remaining, 0);
  });

  test('sum once before rounding across plans, direct focus and current assignment links', () {
    final source = records([
      run('planned', course: 'course-a', plan: 'plan'),
      run('again', course: 'course-a', plan: 'plan', seconds: 25),
      run('course', course: 'course-a'),
      run('task', task: 'completed'),
      run('other-course', course: 'course-b'),
      run('other-task', task: 'other'),
      run('personal', task: 'completed', mode: TaskMode.personal),
      run('old', task: 'archived-task'),
      run('archived', course: 'course-a', archived: true),
      run('unlinked'),
      run('orphan', task: 'missing'),
    ]);
    final detail = CourseDetailCalculator.compute(
      source,
      'course-a',
      courseNow,
    )!;
    expect(detail.metrics.studySeconds, 130);
    expect(detail.metrics.studyMinutes, 2);
    expect(detail.metrics.focusRuns, 4);
    expect(detail.studySessions.single.focusedSeconds, 60);
    expect(CourseMetrics.calculate(source, 'course-b').studySeconds, 70);
  });

  test('duplicate receipts and foreign owners fail before aggregation', () {
    final saved = run('saved', course: 'course-a');
    expect(() => records([saved, saved]), throwsFormatException);
    final foreign = PlanningDocument.fromFields(
      DocumentMetadata(id: 'saved', ownerId: 'bob'),
      saved.kind,
      saved.fields,
    ) as FocusDocument;
    expect(() => records([foreign]), throwsFormatException);
  });

  test(
    'assignment query covers multiple batches and excludes unrelated focus',
    () async {
      final store = ControlledPlanningStore();
      final focus = firestorePlanningRepositories(store).focus;
      expect(await focus.forAssignments({}), isEmpty);
      expect(store.reads, isEmpty);
      final ids = {for (var i = 0; i < 23; i++) 'assignment-$i'};
      store.records.addAll([
        for (final id in ids) run('receipt-$id', task: id),
        run('personal-run', task: ids.first, mode: TaskMode.personal),
        run('hidden-run', task: ids.last, archived: true),
        run('course-run', course: 'course-a'),
      ]);
      final result = await focus.forAssignments(ids);
      expect(result.map((r) => r.taskId), unorderedEquals(ids));
      expect(store.reads, {TaskMode.campus: 3});
      expect(store.writes, 0);
    },
  );
}
