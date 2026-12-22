import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_order.dart';

void main() {
  final now = DateTime.utc(2026, 12, 4, 23, 30);
  for (final mode in TaskMode.values) {
    test(
      'FR-I03 $mode yields the same pending order for every input permutation tested',
      () {
        Task item(
          String id, {
          String? due = '2026-12-05',
          TaskPriority priority = TaskPriority.normal,
          int? minutes,
          TaskStatus status = TaskStatus.toDo,
        }) => Task(
          id: id,
          mode: mode,
          title: 'Same title',
          courseId: mode == TaskMode.campus && id == 'b' ? 'course' : null,
          dueDate: due,
          priority: priority,
          status: status,
          attributes: TaskAttributes(estimatedMinutes: minutes),
        );
        final tasks = [
          item('unknown'),
          item('undated', due: null, priority: TaskPriority.high),
          item('overdue', due: '2026-12-04', priority: TaskPriority.low),
          item('done', due: '2026-12-01', status: TaskStatus.completed),
          item('a', minutes: 15),
          item('b', minutes: 15, status: TaskStatus.inProgress),
          item('quick', minutes: 1),
          item('important', priority: TaskPriority.high, minutes: 1440),
          item('next', due: '2026-12-06', minutes: 90),
          item('last', due: '2026-12-07', minutes: 5),
          item('high-later', due: '2026-12-08', priority: TaskPriority.high),
          Task(
            id: 'other',
            title: 'Private',
            mode: TaskMode.values.firstWhere((m) => m != mode),
          ),
        ];
        const expected = [
          'overdue',
          'important',
          'quick',
          'a',
          'b',
          'unknown',
          'high-later',
          'next',
          'last',
          'undated',
        ];
        for (var seed = 0; seed < 50; seed++) {
          final input = tasks.toList()..shuffle(Random(seed));
          final before = List<Task>.of(input);
          final order = TaskOrder.suggest(
            input,
            mode: mode,
            now: now,
            timeZone: 'Africa/Cairo',
          );
          expect(order.today, '2026-12-05');
          expect(
            order.rows.map((r) => r.task.id),
            expected,
            reason: 'seed $seed',
          );
          expect(input, before);
        }
      },
    );
  }

  test('only local Campus order links can be restored', () {
    expect(
      AppRoutes.destination('/campus/task-order?from=other'),
      '/campus/task-order',
    );
    expect(
      AppRoutes.destination('https://example.com/campus/task-order'),
      isNull,
    );
    expect(AppRoutes.destination('/personal/task-order'), isNull);
  });
}
