import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/field_validation.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/personal/domain/personal_planner.dart';
import 'package:tarteeb/features/personal/application/personal_planner_provider.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/tasks/application/task_actions.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

Task block(
  String id,
  DateTime start,
  DateTime end, {
  TaskMode mode = TaskMode.personal,
  TaskStatus status = TaskStatus.toDo,
}) => Task(
  id: id,
  title: id,
  mode: mode,
  status: status,
  startsAt: start,
  endsAt: end,
  dueDate: '2027-01-01',
);
Map<IntervalField, String> input(
  String startDate,
  String startTime,
  String endDate,
  String endTime,
) => {
  IntervalField.startDate: startDate,
  IntervalField.startTime: startTime,
  IntervalField.endDate: endDate,
  IntervalField.endTime: endTime,
};

class PendingPlanTasks extends InMemoryTaskRepository {
  PendingPlanTasks() : super([]);
  final gate = Completer<List<Task>>();
  @override
  Future<List<Task>> fetchTasks(TaskMode mode) => gate.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('day/week use scheduled intervals independent of deadlines and exclude Campus', () {
    final tasks = [
      block(
        'overnight',
        DateTime.utc(2026, 12, 4, 23),
        DateTime.utc(2026, 12, 5, 1),
      ),
      block(
        'midnight',
        DateTime.utc(2026, 12, 4, 22),
        DateTime.utc(2026, 12, 5),
      ),
      block(
        'done',
        DateTime.utc(2026, 12, 4, 8),
        DateTime.utc(2026, 12, 4, 9),
        status: TaskStatus.completed,
      ),
      block(
        'campus',
        DateTime.utc(2026, 12, 4, 8),
        DateTime.utc(2026, 12, 4, 9),
        mode: TaskMode.campus,
      ),
      const Task(
        id: 'unplanned',
        title: 'Unplanned',
        mode: TaskMode.personal,
        dueDate: '2026-12-04',
      ),
      const Task(
        id: 'done-unplanned',
        title: 'Done',
        mode: TaskMode.personal,
        status: TaskStatus.completed,
      ),
    ];
    final week = PersonalPlanner.compute(
      tasks,
      CalendarSelection(DateTime.utc(2026, 12, 4), view: CalendarView.week),
      'UTC',
    );
    expect(week.days.length, 7);
    expect(week.days.first.date, DateTime.utc(2026, 11, 30));
    expect(week.scheduledCount, 3);
    expect(week.unplanned.single.id, 'unplanned');
    expect(week.days[4].tasks.map((t) => t.id), [
      'done',
      'midnight',
      'overnight',
    ]);
    expect(week.days[5].tasks.single.id, 'overnight');
    expect(week.days[4].overlaps(week.days[4].tasks.last), isTrue);
    expect(week.days[4].overlaps(week.days[4].tasks.first), isFalse);
    final day = PersonalPlanner.compute(
      tasks,
      CalendarSelection(DateTime.utc(2026, 12, 4), view: CalendarView.day),
      'UTC',
    );
    expect(
      day.days.single.tasks.map((t) => t.id),
      week.days[4].tasks.map((t) => t.id),
    );
    expect(() => day.days.clear(), throwsUnsupportedError);
    expect(() => day.days.single.tasks.clear(), throwsUnsupportedError);
  });

  test('timezone placement, DST gaps, overnight and invalid/leap dates', () {
    final converted = PersonalPlanner.validate(
      input('2026-12-04', '09:00', '2026-12-04', '10:00'),
      'Africa/Cairo',
    );
    expect(converted.start, DateTime.utc(2026, 12, 4, 7));
    expect(converted.isValid, isTrue);
    expect(
      PersonalPlanner.validate(
        input('2026-03-08', '02:30', '2026-03-08', '04:00'),
        'America/New_York',
      ).isValid,
      isFalse,
    );
    expect(
      PersonalPlanner.validate(
        input('2026-02-29', '09:00', '2026-03-01', '10:00'),
        'UTC',
      ).isValid,
      isFalse,
    );
    expect(
      PersonalPlanner.validate(
        input('2028-02-29', '23:00', '2028-03-01', '01:00'),
        'UTC',
      ).isValid,
      isTrue,
    );
    expect(
      PersonalPlanner.validate(
        input('2026-12-04', '25:00', '2026-12-04', '10:00'),
        'UTC',
      ).isValid,
      isFalse,
    );
    expect(
      PersonalPlanner.validate(
        input('2026-12-04', '10:00', '2026-12-04', '10:00'),
        'UTC',
      ).isValid,
      isFalse,
    );
    expect(PersonalPlanner.validate({}, 'UTC').errors.length, 4);
    final task = block(
      'offset',
      DateTime.utc(2026, 12, 4, 23),
      DateTime.utc(2026, 12, 5),
    );
    final day = PersonalPlanner.compute(
      [task],
      CalendarSelection(DateTime.utc(2026, 12, 5), view: CalendarView.day),
      'Pacific/Kiritimati',
    );
    expect(day.days.single.tasks.single.id, 'offset');
    expect(
      PersonalPlanner.inputFor(
        task.startsAt,
        task.endsAt,
        'Pacific/Kiritimati',
      )[IntervalField.startTime],
      '13:00',
    );
  });

  test('year limits and repeated times remain deterministic', () {
    for (final date in [DateTime.utc(1), DateTime.utc(9999, 12, 31)]) {
      final plan = PersonalPlanner.compute(
        [],
        CalendarSelection(date, view: CalendarView.week),
        'UTC',
      );
      expect(
        plan.days.every((d) => d.date.year >= 1 && d.date.year <= 9999),
        isTrue,
      );
    }
    final fields = input('2026-11-01', '01:30', '2026-11-01', '03:00');
    final first = PersonalPlanner.validate(fields, 'America/New_York');
    expect(first.isValid, isTrue);
    expect(
      first.start,
      PersonalPlanner.validate(fields, 'America/New_York').start,
    );
  });

  test('schedule patches preserve latest deadline/checklist/notes and remove idempotently', () async {
    final due = DateTime.utc(2027);
    final original = Task(
      id: 'a',
      title: 'A',
      mode: TaskMode.personal,
      dueAt: due,
      checklist: TaskChecklist([
        const ChecklistItem(id: 'step', title: 'Step', isCompleted: true),
      ]),
    );
    final repo = InMemoryTaskRepository([
      original,
      const Task(id: 'campus', title: 'Campus', mode: TaskMode.campus),
    ]);
    await repo.updateTask(original.copyWith(notes: 'Remote notes'));
    final changed = <TaskMode>[];
    final actions = TaskActions(repo, changed.add);
    final saved = await actions.schedule(
      original,
      DateTime.utc(2026, 12, 4, 9),
      DateTime.utc(2026, 12, 4, 10),
    );
    expect(saved.notes, 'Remote notes');
    expect(saved.dueAt, due);
    expect(saved.checklist.completed, 1);
    await actions.schedule(original, null, null);
    await actions.schedule(original, null, null);
    final task = (await repo.fetchTasks(TaskMode.personal)).single;
    expect(task.startsAt, isNull);
    expect(task.endsAt, isNull);
    expect(task.dueAt, due);
    expect(changed, everyElement(TaskMode.personal));
    await expectLater(
      repo.setPersonalSchedule(id: 'campus', start: null, end: null),
      throwsA(isA<RepositoryFailure>()),
    );
    await expectLater(
      repo.setPersonalSchedule(id: 'a', start: DateTime.utc(2026), end: null),
      throwsArgumentError,
    );
    await repo.deleteTask(original);
    await expectLater(
      repo.setPersonalSchedule(id: 'a', start: null, end: null),
      throwsA(isA<RepositoryFailure>()),
    );
  });

  test('provider recomputes after scheduling and retains selection during navigation', () async {
    final task = const Task(id: 'a', title: 'A', mode: TaskMode.personal);
    final repo = InMemoryTaskRepository([task]);
    final container = ProviderContainer(
      overrides: [
        taskRepositoryProvider.overrideWithValue(repo),
        appClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 4)),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(personalPlanProvider, (_, _) {});
    expect(
      (await container.read(personalPlanProvider.future)).unplanned.length,
      1,
    );
    container
        .read(personalPlannerSelectionProvider.notifier)
        .select(DateTime.utc(2026, 12, 5), CalendarView.week);
    await container
        .read(taskActionsProvider)
        .schedule(
          task,
          DateTime.utc(2026, 12, 5, 9),
          DateTime.utc(2026, 12, 5, 10),
        );
    expect(
      (await container.read(personalPlanProvider.future)).scheduledCount,
      1,
    );
    sub.close();
    await container.pump();
    container.listen(personalPlanProvider, (_, _) {});
    expect(
      (await container.read(personalPlanProvider.future)).selection.view,
      CalendarView.week,
    );
  });

  test(
    'repository replacement drops selection and late previous-owner data',
    () async {
      final old = PendingPlanTasks();
      final next = InMemoryTaskRepository([]);
      final container = ProviderContainer(
        overrides: [
          taskRepositoryProvider.overrideWithValue(old),
          appClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 4)),
        ],
      );
      addTearDown(container.dispose);
      container.listen(personalPlanProvider, (_, _) {});
      container
          .read(personalPlannerSelectionProvider.notifier)
          .select(DateTime.utc(2028), CalendarView.week);
      container.updateOverrides([
        taskRepositoryProvider.overrideWithValue(next),
        appClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 4)),
      ]);
      await container.pump();
      old.gate.complete([
        const Task(id: 'secret', title: 'Old owner', mode: TaskMode.personal),
      ]);
      final plan = await container.read(personalPlanProvider.future);
      expect(plan.unplanned, isEmpty);
      expect(plan.selection.view, CalendarView.day);
    },
  );
}
