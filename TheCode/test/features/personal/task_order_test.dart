import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_order.dart';

void main() {
  final now = DateTime.utc(2028, 2, 29, 12);
  Task task(
    String id, {
    String? due,
    DateTime? at,
    int? minutes,
    TaskPriority priority = TaskPriority.normal,
    TaskStatus status = TaskStatus.toDo,
    TaskMode mode = TaskMode.personal,
  }) => Task(
    id: id,
    title: 'Same title',
    mode: mode,
    dueDate: due,
    dueAt: at,
    priority: priority,
    attributes: TaskAttributes(estimatedMinutes: minutes),
    status: status,
  );

  TaskOrder suggest(
    Iterable<Task> tasks, {
    DateTime? clock,
    String zone = 'UTC',
  }) => TaskOrder.suggest(
    tasks,
    mode: TaskMode.personal,
    now: clock ?? now,
    timeZone: zone,
  );

  test(
    'FR-P17 groups by urgency then priority, deadline, estimate and stable ID',
    () {
      final tasks = [
        task('a', minutes: 10),
        task('b', minutes: 10),
        task('unknown'),
        task('later', due: '2028-03-01', priority: TaskPriority.high),
        task('near', due: '2028-03-02', minutes: 45),
        task('far', due: '2028-03-03', minutes: 1),
        task('today', due: '2028-02-29', priority: TaskPriority.low),
        task(
          'important',
          due: '2028-02-29',
          priority: TaskPriority.high,
          minutes: 90,
        ),
        task(
          'ongoing',
          due: '2028-02-29',
          status: TaskStatus.inProgress,
          minutes: 25,
        ),
        task('quick', due: '2028-02-29', minutes: 5),
        task('late', due: '2028-02-28', priority: TaskPriority.low),
        task('done', due: '2028-02-26', status: TaskStatus.completed),
        task('campus', due: '2028-02-25', mode: TaskMode.campus),
      ];
      final original = List<Task>.of(tasks);
      for (final input in [tasks, tasks.reversed]) {
        final order = suggest(input);
        expect(order.rows.map((r) => r.task.id), [
          'late',
          'important',
          'quick',
          'ongoing',
          'today',
          'later',
          'near',
          'far',
          'a',
          'b',
          'unknown',
        ]);
        expect(() => order.rows.clear(), throwsUnsupportedError);
      }
      expect(tasks, original);
      expect(suggest([]).rows, isEmpty);
      expect(() => suggest(tasks, zone: 'Invalid/Zone'), throwsFormatException);
    },
  );

  test('midnight in the profile zone changes the date group without moving a deadline', () {
    final midnight = DateTime.utc(2028, 2, 29, 15);
    final tasks = [
      task('calendar', due: '2028-02-29'),
      task('instant', at: midnight),
    ];
    final before = suggest(
      tasks,
      clock: midnight.subtract(const Duration(microseconds: 1)),
      zone: 'Asia/Tokyo',
    );
    expect(before.today, '2028-02-29');
    expect(before.rows.map((r) => r.urgency), [
      TaskUrgency.today,
      TaskUrgency.later,
    ]);
    final at = suggest(tasks, clock: midnight, zone: 'Asia/Tokyo');
    expect(at.today, '2028-03-01');
    expect(at.rows.map((r) => r.urgency), [
      TaskUrgency.overdue,
      TaskUrgency.today,
    ]);
    final after = suggest(
      tasks,
      clock: midnight.add(const Duration(microseconds: 1)),
      zone: 'Asia/Tokyo',
    );
    expect(after.rows.every((r) => r.urgency == TaskUrgency.overdue), isTrue);
  });

  test('repeated DST hour sorts by instant, then untimed deadlines, without using block duration', () {
    final first = DateTime.utc(2026, 11, 1, 5, 30);
    final second = DateTime.utc(2026, 11, 1, 6, 15);
    final order = suggest(
      [
        task('untimed', due: '2026-11-01', minutes: 1),
        task('second', at: second, minutes: 5),
        task('first', at: first, minutes: 30),
        task(
          'block',
          due: '2026-11-01',
        ).copyWith(startsAt: first, endsAt: second),
      ],
      clock: DateTime.utc(2026, 11, 1, 4),
      zone: 'America/New_York',
    );
    expect(order.rows.map((r) => r.task.id), [
      'first',
      'second',
      'untimed',
      'block',
    ]);
    expect(order.rows.map((r) => r.localDeadline?.hour), [1, 1, null, null]);
  });

  test(
    'a completed occurrence stays hidden until the next daily or weekly date',
    () {
      for (final frequency in RepeatFrequency.values) {
        final series =
            task(
              'series',
              due: '2028-02-29',
              status: TaskStatus.completed,
            ).copyWith(
              repeat: TaskRepeat(
                frequency,
                '2028-02-29',
                completed: ['2028-02-29'],
              ),
            );
        final next = now.add(
          Duration(days: frequency == RepeatFrequency.daily ? 1 : 7),
        );
        expect(suggest([series]).rows, isEmpty);
        final row = suggest([series], clock: next).rows.single;
        expect(row.urgency, TaskUrgency.today);
        expect(row.task.isCompleted, isFalse);
        expect(series.isCompleted, isTrue);
      }
    },
  );

  test('navigation restores the Personal destination only', () {
    expect(
      AppRoutes.destination('/personal/suggested-order'),
      '/personal/suggested-order',
    );
    expect(AppRoutes.destination('/campus/suggested-order'), isNull);
  });
}
