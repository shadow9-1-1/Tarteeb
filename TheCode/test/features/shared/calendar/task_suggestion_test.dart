import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/campus/domain/schedule_conflicts.dart';
import 'package:tarteeb/features/shared/calendar/data/task_calendar_repository.dart';
import 'package:tarteeb/features/shared/calendar/domain/task_suggestion.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import 'calendar_test.dart' show event, meta;

void main() {
  const mode = TaskMode.campus;
  DateTime at(int h, [int m = 0]) => DateTime.utc(2027, 1, 4, h, m);
  final gap = (start: at(8), end: at(9));
  TaskDocument task(
    String id, {
    int minutes = 30,
    TaskPriority priority = TaskPriority.normal,
  }) => TaskDocument(
    metadata: meta(id),
    mode: mode,
    title: id,
    priority: priority,
    estimatedMinutes: minutes,
  );
  final lab = task('lab');
  PlanningRecords data({
    List<TaskDocument>? tasks,
    List<CalendarDocument> events = const [],
    String zone = 'UTC',
  }) => PlanningRecords(
    ownerId: 'alice',
    timeZone: zone,
    tasks: tasks ?? [lab],
    calendar: events,
  );

  test('FR-I04 deterministic alternatives include exact fits and exclude linked tasks', () {
    final tasks = [
      task('long', minutes: 61),
      lab,
      task('priority', priority: TaskPriority.high, minutes: 60),
      task('linked'),
      TaskDocument(
        metadata: meta('other'),
        mode: TaskMode.personal,
        title: 'Private',
      ),
    ];
    for (final input in [tasks, tasks.reversed.toList()]) {
      final records = data(
        tasks: input,
        events: [
          event(
            'explicit',
            at(12),
            at(13),
            source: CalendarSource.task,
            sourceId: 'linked',
          ),
        ],
      );
      final choices = TaskSuggestion.forGap(records, mode, gap, at(7));
      expect(choices.map((c) => c.task.id), ['priority', 'lab']);
      expect(choices.first.end, at(9));
      expect(choices.last.end, at(8, 30));
      expect(lab.startsAt, isNull);
      expect(
        TaskSuggestion.forGap(records, mode, gap, at(8)).single.start,
        at(8, 1),
      );
      expect(TaskSuggestion.forGap(records, mode, gap, at(8, 31)), isEmpty);
    }
  });

  test('revalidation rejects occupied, expired, edited, missing and foreign previews without substitution', () {
    final choice = TaskSuggestion.forGap(data(), mode, gap, at(7)).single;
    bool valid(PlanningRecords records, DateTime now) => choice.canApply(
      records,
      (r, a, b) => CampusSchedule(r).between(a, b),
      now,
    );
    expect(
      valid(data(events: [event('next', at(8, 30), at(9))]), at(7)),
      isTrue,
    );
    expect(valid(data(), at(8)), isFalse);
    for (final records in [
      data(events: [event('late', at(7), at(8, 1))]),
      data(zone: 'Asia/Tokyo'),
      data(tasks: []),
      data(tasks: [task('lab', minutes: 10)]),
      PlanningRecords(ownerId: 'bob', timeZone: 'UTC'),
    ]) {
      expect(valid(records, at(7)), isFalse);
    }
  });

  test('a concurrent interval change between check and write is rejected by the adapter', () async {
    final tasks = InMemoryTaskRepository([
      const Task(id: 'read', title: 'Read', mode: TaskMode.personal),
    ]);
    final snapshot = await TaskCalendarRepository(tasks)
        .read(TaskMode.personal);
    final choice = TaskSuggestion.forGap(
      snapshot,
      TaskMode.personal,
      gap,
      at(7),
    ).single;
    await tasks.setPersonalSchedule(id: 'read', start: at(10), end: at(11));
    await expectLater(
      tasks.applySuggestion(choice),
      throwsA(
        isA<RepositoryFailure>().having(
          (f) => f.kind,
          'kind',
          FailureKind.conflict,
        ),
      ),
    );
    expect((await tasks.fetchTasks(TaskMode.personal)).single.startsAt, at(10));
  });
}
