import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/features/personal/domain/eisenhower_matrix.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_order.dart';

void main() {
  final midnight = DateTime.utc(2028, 2, 29, 15);
  EisenhowerMatrix matrix(
    List<Task> tasks, {
    DateTime? now,
    TaskMode mode = TaskMode.personal,
  }) => EisenhowerMatrix.fromOrder(
    TaskOrder.suggest(
      tasks,
      mode: mode,
      now: now ?? midnight,
      timeZone: 'Asia/Tokyo',
    ),
  );
  Task item(
    String id, {
    String? date,
    TaskPriority priority = TaskPriority.high,
    TaskStatus status = TaskStatus.toDo,
    DateTime? instant,
    TaskMode mode = TaskMode.personal,
  }) => Task(
    id: id,
    title: 'Same title',
    mode: mode,
    priority: priority,
    dueDate: date,
    dueAt: instant,
    status: status,
  );

  test('open Personal tasks belong to one quadrant in suggested order', () {
    final tasks = [
      item('today', date: '2028-03-01', status: TaskStatus.inProgress),
      item('late', date: '2028-02-29'),
      item('later', date: '2028-03-02'),
      item('undated'),
      item('due', priority: TaskPriority.normal, instant: midnight),
      item('low', priority: TaskPriority.low, date: '2028-02-29'),
      item('optional', priority: TaskPriority.low),
      item('normal', priority: TaskPriority.normal, date: '2028-03-02'),
      item('complete', status: TaskStatus.completed),
      item('campus', mode: TaskMode.campus),
    ];
    final result = matrix(tasks.reversed.toList());
    Iterable<String> ids(Quadrant q) => result[q].map((row) => row.task.id);
    expect(ids(Quadrant.doNow), ['late', 'today']);
    expect(ids(Quadrant.schedule), ['later', 'undated']);
    expect(ids(Quadrant.delegate), ['low', 'due']);
    expect(ids(Quadrant.reconsider), ['normal', 'optional']);
    expect(result.total, 8);
    expect(() => result[Quadrant.doNow].clear(), throwsUnsupportedError);
    expect(matrix(tasks, mode: TaskMode.campus).total, 0);
    expect(matrix([]).groups.keys, Quadrant.values);
  });

  test('profile midnight moves exact and date-only deadlines and starts the next occurrence', () {
    final tasks = [
      item('clock', instant: midnight),
      item('day', date: '2028-03-01'),
      item('repeat', date: '2028-02-29', status: TaskStatus.completed).copyWith(
        repeat: TaskRepeat(
          RepeatFrequency.daily,
          '2028-02-29',
          completed: ['2028-02-29'],
        ),
      ),
    ];
    final before = matrix(
      tasks,
      now: midnight.subtract(const Duration(seconds: 1)),
    );
    expect(before[Quadrant.schedule], hasLength(2));
    expect(before[Quadrant.doNow], isEmpty);
    final after = matrix(tasks);
    expect(after.today, '2028-03-01');
    expect(after[Quadrant.doNow], hasLength(3));
    expect(after[Quadrant.schedule], isEmpty);
    expect(tasks.last.isCompleted, isTrue);
  });

  test('matrix navigation can only restore inside Personal', () {
    expect(
      AppRoutes.destination('/personal/eisenhower'),
      '/personal/eisenhower',
    );
    expect(AppRoutes.destination('/campus/eisenhower'), isNull);
  });
}
