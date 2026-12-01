import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/field_validation.dart';
import 'package:tarteeb/features/shared/tasks/application/task_editor_view_model.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  test('unchanged persisted intervals preserve sub-minute precision', () {
    final start = DateTime(2026, 12, 1, 10, 0, 10);
    final end = DateTime(2026, 12, 1, 10, 0, 40);
    final original = Task(
      id: 'timed',
      title: 'Quick task',
      mode: TaskMode.personal,
      startsAt: start,
      endsAt: end,
    );
    final result = const TaskEditorViewModel().validate(
      title: 'Renamed task',
      notes: '',
      dueDate: '',
      schedule: intervalInputFor(start, end),
      original: original,
    );
    expect(result.isValid, isTrue);
    expect(result.interval.start, start);
    expect(result.interval.end, end);
  });
  test('strict dates and times reject rollover, missing components and malformed input', () {
    for (final value in [
      '2026-02-29',
      '2026-04-31',
      '0000-01-01',
      '2026-13-01',
      '2026-1-01',
      '2026-01-01T00:00:00Z',
    ]) {
      expect(validateDate(value), isNotNull, reason: value);
    }
    for (final value in [
      '2024-02-29',
      '2000-02-29',
      '0001-01-01',
      '9999-12-31',
    ]) {
      expect(validateDate(value), isNull, reason: value);
    }
    for (final value in [
      '24:00',
      '12:60',
      '-1:00',
      '9:00',
      '09:1',
      '9am',
      '10:00:00',
    ]) {
      expect(validateTime(value), isNotNull, reason: value);
    }
    for (final value in ['00:00', '09:01', '23:59']) {
      expect(validateTime(value), isNull);
    }
    expect(validateDate('', required: true), isNotNull);
    expect(validateTime('', required: true), isNotNull);
    expect(validateTime(null), isNull);
  });

  test(
    'form returns ordered, immutable field errors and optional interval state',
    () {
      const model = TaskEditorViewModel();
      var result = model.validate(
        title: ' \n\t',
        notes: '',
        dueDate: '2026-02-30',
        schedule: {},
      );
      expect(result.isValid, isFalse);
      expect(result.firstInvalid, TaskEditorField.title);
      expect(result.errors.keys, [
        TaskEditorField.title,
        TaskEditorField.dueDate,
      ]);
      expect(() => result.errors.clear(), throwsUnsupportedError);
      result = model.validate(
        title: 'Task',
        notes: '',
        dueDate: ' 2024-02-29 ',
        schedule: {IntervalField.startDate: '2026-12-01'},
      );
      expect(result.errors.keys, [
        TaskEditorField.startTime,
        TaskEditorField.endDate,
        TaskEditorField.endTime,
      ]);
      result = model.validate(
        title: 'Task',
        notes: '',
        dueDate: '',
        schedule: {},
      );
      expect(result.isValid, isTrue);
      expect(result.interval.start, isNull);
      expect(result.interval.end, isNull);
    },
  );

  test('end must follow start; overnight intervals use the end date', () {
    IntervalValidation interval(String endDate, String endTime) =>
        validateIntervalInput({
          IntervalField.startDate: '2026-12-01',
          IntervalField.startTime: '23:30',
          IntervalField.endDate: endDate,
          IntervalField.endTime: endTime,
        });
    for (final time in ['23:29', '23:30']) {
      expect(
        interval('2026-12-01', time).errors[IntervalField.endTime],
        'End must be later than start.',
      );
    }
    final valid = interval('2026-12-02', '00:30');
    expect(valid.isValid, isTrue);
    expect(valid.end!.difference(valid.start!), const Duration(hours: 1));
    final invalidTime = interval('2026-12-02', '24:00');
    expect(invalidTime.errors[IntervalField.endTime], contains('00:00–23:59'));
  });

  test('repository blocks invalid writes and preserves persisted intervals through status changes', () async {
    final repository = InMemoryTaskRepository([]);
    final start = DateTime.utc(2026, 12, 1, 12);
    for (final (a, b) in [
      (start, null),
      (null, start),
      (start, start),
      (start, start.subtract(const Duration(minutes: 1))),
    ]) {
      await expectLater(
        repository.createTask(
          mode: TaskMode.personal,
          title: 'Bad',
          startsAt: a,
          endsAt: b,
        ),
        throwsArgumentError,
      );
      expect(await repository.fetchTasks(TaskMode.personal), isEmpty);
    }
    final task = await repository.createTask(
      mode: TaskMode.personal,
      title: 'Valid',
      startsAt: start,
      endsAt: start.add(const Duration(hours: 1)),
    );
    await expectLater(
      repository.updateTask(task.copyWith(title: ' \n ')),
      throwsArgumentError,
    );
    await expectLater(
      repository.updateTask(task.copyWith(endsAt: start)),
      throwsArgumentError,
    );
    final completed = await repository.updateTask(
      task.copyWith(status: TaskStatus.completed),
    );
    expect(completed.startsAt, start);
    expect(completed.endsAt, start.add(const Duration(hours: 1)));
    await repository.updateTask(completed.copyWith(clearInterval: true));
    expect(
      (await repository.fetchTasks(TaskMode.personal)).single.startsAt,
      isNull,
    );
    expect(await repository.fetchTasks(TaskMode.campus), isEmpty);
  });
}
