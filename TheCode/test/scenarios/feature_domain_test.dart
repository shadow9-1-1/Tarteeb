import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/field_validation.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/campus/domain/assignment_draft.dart';
import 'package:tarteeb/features/campus/domain/assignment_order.dart';
import 'package:tarteeb/features/campus/domain/course_detail.dart';
import 'package:tarteeb/features/campus/domain/exam_form.dart';
import 'package:tarteeb/features/personal/data/in_memory_habit_completion_repository.dart';
import 'package:tarteeb/features/personal/data/in_memory_habit_repository.dart';
import 'package:tarteeb/features/personal/domain/habit_completion.dart';
import 'package:tarteeb/features/personal/domain/habit_schedule.dart';
import 'package:tarteeb/features/personal/domain/personal_planner.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

DocumentMetadata _meta(String id) => DocumentMetadata(id: id, ownerId: 'alice');
Matcher _failure(FailureKind kind) =>
    throwsA(isA<RepositoryFailure>().having((e) => e.kind, 'kind', kind));

void main() {
  group('UC-03', () {
    final now = DateTime.utc(2028, 2, 28, 6);
    CourseDocument course(String id, {bool archived = false}) => CourseDocument(
      metadata: _meta(id),
      code: 'CS101',
      title: 'Computing',
      term: id,
      archived: archived,
    );
    final spring = course('Spring'), fall = course('Fall');
    PlanningRecords records({
      List<TaskDocument> tasks = const [],
      List<CalendarDocument> exams = const [],
    }) => PlanningRecords(
      ownerId: 'alice',
      timeZone: 'Africa/Cairo',
      courses: [spring, fall],
      tasks: tasks,
      calendar: exams,
    );

    test(
      'same-code courses keep distinct assignments and completion totals',
      () {
        final empty = records();
        expect(
          AssignmentOrder.compute(empty, AssignmentSort.dueDate).entries,
          isEmpty,
        );
        expect(
          CourseDetailCalculator.compute(
            empty,
            'Spring',
            now,
          )!.metrics.completion,
          isNull,
        );
        const draft = AssignmentDraft(title: 'Report', dueDate: '2028-02-29');
        expect(
          () => draft.document(_meta('bad'), course('Old', archived: true)),
          _failure(FailureKind.conflict),
        );
        final task = draft.document(_meta('report'), spring);
        final updated = PlanningDocument.fromFields(
          task.metadata,
          DocumentKind.task,
          {
            ...task.fields,
            'title': 'Final report',
            'status': TaskStatus.completed.name,
          },
        ) as TaskDocument;
        final snapshot = records(
          tasks: [updated, draft.document(_meta('second'), fall)],
        );
        final detail = CourseDetailCalculator.compute(snapshot, 'Spring', now)!;
        expect(detail.assignments.single.title, 'Final report');
        expect(detail.metrics.completion, 1);
        expect(
          CourseDetailCalculator.compute(
            snapshot,
            'Fall',
            now,
          )!.metrics.completion,
          0,
        );
        final academic = AssignmentOrder.compute(
          snapshot,
          AssignmentSort.course,
        ).entries;
        expect(academic, hasLength(2));
        expect(
          academic
              .singleWhere((entry) => entry.task.metadata.id == 'report')
              .course,
          same(spring),
        );
      },
    );

    test('related exam form rejects invalid dates and links a leap-day exam across midnight', () {
      ExamForm exam(String date) => ExamForm(
        date: date,
        time: '23:30',
        duration: '90',
        location: ' Hall A ',
        zone: 'Africa/Cairo',
      );
      expect(
        CourseDetailCalculator.compute(records(), 'Spring', now)!.exams,
        isEmpty,
      );
      for (final date in ['', '2027-02-29', '2028-02-30']) {
        expect(exam(date).errors, contains(ExamField.date));
        expect(
          () => exam(date).document(_meta('invalid'), spring),
          throwsFormatException,
        );
      }
      final valid = exam('2028-02-29');
      expect(
        () => valid.document(_meta('invalid'), null),
        throwsFormatException,
      );
      final saved = valid.document(_meta('exam'), spring);
      expect(saved.startsAt, DateTime.utc(2028, 2, 29, 21, 30));
      expect(saved.endsAt, DateTime.utc(2028, 2, 29, 23));
      final snapshot = records(exams: [saved]);
      expect(
        CourseDetailCalculator.compute(
          snapshot,
          'Spring',
          now,
        )!.exams.single.location,
        'Hall A',
      );
      expect(
        CourseDetailCalculator.compute(snapshot, 'Fall', now)!.exams,
        isEmpty,
      );
      for (final day in [DateTime.utc(2028, 2, 29), DateTime.utc(2028, 3, 1)]) {
        final page = CalendarCalculator.compute(
          snapshot,
          TaskMode.campus,
          CalendarSelection(day, view: CalendarView.day),
        );
        expect(page.days.single.entries.single.id, saved.metadata.id);
      }
    });
  });

  test('UC-04 overnight plans warn only on the overlapping day and allow adjacent blocks', () {
    const zone = 'UTC';
    final newYear = DateTime.utc(2027);
    PersonalPlan plan(DateTime day, List<Task> tasks) =>
        PersonalPlanner.compute(
          tasks,
          CalendarSelection(day, view: CalendarView.day),
          zone,
        );
    expect(plan(newYear, []).days.single.entries, isEmpty);
    final fields = {
      IntervalField.startDate: '2026-12-31',
      IntervalField.startTime: '23:30',
      IntervalField.endDate: '2026-12-31',
      IntervalField.endTime: '23:30',
    };
    expect(
      PersonalPlanner.validate(fields, zone).errors,
      contains(IntervalField.endTime),
    );
    final overnight = PersonalPlanner.validate({
      ...fields,
      IntervalField.endDate: '2027-01-01',
      IntervalField.endTime: '00:30',
    }, zone);
    expect(overnight.errors, isEmpty);
    final tasks = [
      Task(
        id: 'night',
        mode: TaskMode.personal,
        title: 'Write',
        startsAt: overnight.start,
        endsAt: overnight.end,
      ),
      Task(
        id: 'touch',
        mode: TaskMode.personal,
        title: 'Breakfast',
        startsAt: overnight.end,
        endsAt: DateTime.utc(2027, 1, 1, 1),
      ),
      Task(
        id: 'overlap',
        mode: TaskMode.personal,
        title: 'Read',
        startsAt: DateTime.utc(2027),
        endsAt: DateTime.utc(2027, 1, 1, 0, 15),
      ),
      Task(
        id: 'campus',
        mode: TaskMode.campus,
        title: 'Class',
        startsAt: overnight.start,
        endsAt: overnight.end,
      ),
    ];
    final yesterday = plan(DateTime.utc(2026, 12, 31), tasks).days.single;
    expect(yesterday.tasks.single.id, 'night');
    expect(yesterday.conflicts, isEmpty);
    final today = plan(newYear, tasks).days.single;
    expect(today.tasks.map((t) => t.id), ['night', 'overlap', 'touch']);
    expect(today.conflicts.single.start, DateTime.utc(2027));
    expect(today.conflicts.single.end, DateTime.utc(2027, 1, 1, 0, 15));
    expect(today.overlaps(tasks[1]), isFalse);
  });

  test('UC-05 duplicate retries, rest days and a missed scheduled day across a DST weekend', () async {
    final habits = InMemoryHabitRepository('alice');
    final logs = InMemoryHabitCompletionRepository(habits);
    final draft = HabitForm(
      title: 'Stretch',
      weekdays: [DateTime.monday, DateTime.friday],
      startDate: '2026-03-06',
      timeZone: 'America/New_York',
    );
    await habits.create(draft.document(_meta('stretch')));
    final habit = (await habits.list(TaskMode.personal)).single;
    // Local midnight after spring forward in New York.
    final monday = DateTime.utc(2026, 3, 9, 4);
    Future<void> mark(String date) =>
        logs.setCompleted(habit, date, true, now: monday);
    Future<int> streak(DateTime at) async =>
        HabitProgress.streak(habit, await logs.list('stretch'), at);
    expect(await streak(monday), 0);
    for (final invalid in ['2026-02-30', '2026-03-08', '2026-03-13']) {
      await expectLater(mark(invalid), _failure(FailureKind.invalidData));
    }
    expect(await logs.list('stretch'), isEmpty);
    await mark('2026-03-06');
    expect(await streak(monday), 1);
    await Future.wait([mark('2026-03-09'), mark('2026-03-09')]);
    expect(await logs.list('stretch'), hasLength(2));
    expect(await streak(monday), 2);
    expect(await streak(DateTime.utc(2026, 3, 13, 20)), 2);
    expect(await streak(DateTime.utc(2026, 3, 14, 4)), 0);
  });
}
