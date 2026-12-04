import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/personal/domain/personal_day.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../shared/dashboard/dashboard_test.dart' as f;

void main() {
  test('daily tasks retain elapsed deadlines and completed work, excluding other days and mode', () {
    final day = PersonalDayCalculator.compute(
      f.records(
        tasks: [
          f.task('today', mode: TaskMode.personal, dueDate: '2026-12-01'),
          f.task(
            'elapsed',
            mode: TaskMode.personal,
            dueAt: DateTime.utc(2026, 12, 1, 8),
          ),
          f.task(
            'done',
            mode: TaskMode.personal,
            dueDate: '2026-12-01',
            status: TaskStatus.completed,
          ),
          f.task('tomorrow', mode: TaskMode.personal, dueDate: '2026-12-02'),
          f.task('old', mode: TaskMode.personal, dueDate: '2026-11-30'),
          f.task(
            'old-done',
            mode: TaskMode.personal,
            dueDate: '2026-11-30',
            status: TaskStatus.completed,
          ),
          f.task('unscheduled', mode: TaskMode.personal),
          f.task(
            'archived',
            mode: TaskMode.personal,
            archived: true,
            dueDate: '2026-12-01',
          ),
          f.task('campus', dueDate: '2026-12-01'),
        ],
      ),
      f.now,
    );
    expect(day.tasks.map((t) => t.metadata.id), ['today', 'elapsed', 'done']);
    expect(day.completedToday, 1);
    expect(day.overdue.map((t) => t.metadata.id), ['old']);
    expect(day.summary.overdueTasks, 2);
    expect(day.summary.openTasks, 5);
  });

  test('scheduled interval and calendar block include a task with a future deadline once', () {
    final day = PersonalDayCalculator.compute(
      f.records(
        tasks: [
          f.task(
            'scheduled',
            mode: TaskMode.personal,
            dueDate: '2026-12-10',
            startsAt: DateTime.utc(2026, 11, 30, 23),
            endsAt: DateTime.utc(2026, 12, 1, 1),
          ),
          f.task('linked', mode: TaskMode.personal, dueDate: '2026-12-09'),
        ],
        calendar: [
          f.event(
            'block',
            mode: TaskMode.personal,
            source: CalendarSource.task,
            sourceId: 'linked',
          ),
          f.event(
            'second-block',
            mode: TaskMode.personal,
            source: CalendarSource.task,
            sourceId: 'linked',
          ),
        ],
      ),
      f.now,
    );
    expect(day.tasks.map((t) => t.metadata.id), ['linked', 'scheduled']);
    expect(day.events.length, 2);
  });

  test('events retain ended and overnight intervals with exclusive end boundary and valid links', () {
    final day = PersonalDayCalculator.compute(
      f.records(
        tasks: [
          f.task('done', mode: TaskMode.personal, status: TaskStatus.completed),
        ],
        calendar: [
          f.event(
            'ended',
            mode: TaskMode.personal,
            start: DateTime.utc(2026, 12, 1, 8),
            end: DateTime.utc(2026, 12, 1, 9),
          ),
          f.event(
            'overnight',
            mode: TaskMode.personal,
            start: DateTime.utc(2026, 11, 30, 23),
            end: DateTime.utc(2026, 12, 1, 1),
          ),
          f.event(
            'boundary-end',
            mode: TaskMode.personal,
            start: DateTime.utc(2026, 11, 30, 23),
            end: DateTime.utc(2026, 12, 1),
          ),
          f.event(
            'boundary-start',
            mode: TaskMode.personal,
            start: DateTime.utc(2026, 12, 2),
            end: DateTime.utc(2026, 12, 2, 1),
          ),
          f.event(
            'missing',
            mode: TaskMode.personal,
            source: CalendarSource.habit,
            sourceId: 'missing',
          ),
          f.event(
            'done-event',
            mode: TaskMode.personal,
            source: CalendarSource.task,
            sourceId: 'done',
          ),
          f.event('campus'),
        ],
      ),
      f.now,
    );
    expect(day.events.map((e) => e.metadata.id), [
      'overnight',
      'ended',
      'done-event',
    ]);
    expect(day.completedToday, 1);
  });

  test(
    'profile midnight and zone override recompute without changing records',
    () {
      final records = f.records(
        tasks: [
          f.task('today', mode: TaskMode.personal, dueDate: '2026-12-01'),
          f.task(
            'next',
            mode: TaskMode.personal,
            dueAt: DateTime.utc(2026, 12, 1, 22),
          ),
        ],
      );
      final before = PersonalDayCalculator.compute(
        records,
        DateTime.utc(2026, 12, 1, 21, 59),
        timeZone: 'Africa/Cairo',
      );
      final after = PersonalDayCalculator.compute(
        records,
        DateTime.utc(2026, 12, 1, 22),
        timeZone: 'Africa/Cairo',
      );
      expect(before.tasks.map((t) => t.metadata.id), ['today']);
      expect(after.tasks.map((t) => t.metadata.id), ['next']);
      expect(after.overdue.map((t) => t.metadata.id), ['today']);
      expect(after.date, '2026-12-02');
      expect(records.tasks.first.dueDate, '2026-12-01');
    },
  );

  test('habits include untimed and elapsed actions in their own zone and exclude inactive schedules', () {
    final day = PersonalDayCalculator.compute(
      f.records(
        habits: [
          f.habit('anytime'),
          f.habit('morning', minute: 480),
          f.habit('future', start: '2026-12-02'),
          f.habit('wrong-weekday', days: [1]),
          f.habit('tokyo', zone: 'Asia/Tokyo', days: [3]),
          HabitDocument(
            metadata: f.meta('archived'),
            title: 'Archived',
            weekdays: [2],
            timeZone: 'UTC',
            startDate: '2026-01-01',
            archived: true,
          ),
        ],
      ),
      DateTime.utc(2026, 12, 1, 15),
    );
    expect(day.habits.map((a) => a.habit.metadata.id), [
      'anytime',
      'tokyo',
      'morning',
    ]);
    expect(day.habits[1].date, '2026-12-02');
    expect(day.habits.first.reminderAt, isNull);
    expect(day.habits.last.reminderAt!.toUtc(), DateTime.utc(2026, 12, 1, 8));
  });

  test(
    'DST gap keeps action without inventing reminder; fold yields one action',
    () {
      final records = f.records(
        habits: [
          f.habit('gap', zone: 'America/New_York', days: [7], minute: 150),
        ],
      );
      final gap = PersonalDayCalculator.compute(
        records,
        DateTime.utc(2026, 3, 8, 12),
      );
      expect(gap.habits.single.reminderAt, isNull);
      final fold = PersonalDayCalculator.compute(
        records,
        DateTime.utc(2026, 11, 1, 12),
      );
      expect(fold.habits.single.reminderAt, isNotNull);
    },
  );

  test('23/25-hour local days use local calendar boundaries', () {
    for (final (now, start, end) in [
      (
        DateTime.utc(2026, 3, 8, 12),
        DateTime.utc(2026, 3, 8, 5),
        DateTime.utc(2026, 3, 9, 4),
      ),
      (
        DateTime.utc(2026, 11, 1, 12),
        DateTime.utc(2026, 11, 1, 4),
        DateTime.utc(2026, 11, 2, 5),
      ),
    ]) {
      final day = PersonalDayCalculator.compute(
        f.records(
          tasks: [
            f.task('start', mode: TaskMode.personal, dueAt: start),
            f.task(
              'last',
              mode: TaskMode.personal,
              dueAt: end.subtract(const Duration(seconds: 1)),
            ),
            f.task('end', mode: TaskMode.personal, dueAt: end),
          ],
        ),
        now,
        timeZone: 'America/New_York',
      );
      expect(day.tasks.map((t) => t.metadata.id), ['start', 'last']);
    }
  });

  test('empty and tied results are deterministic and immutable', () {
    final day = PersonalDayCalculator.compute(
      f.records(
        tasks: [
          f.task('b', mode: TaskMode.personal, dueDate: '2026-12-01'),
          f.task('a', mode: TaskMode.personal, dueDate: '2026-12-01'),
        ],
      ),
      f.now,
    );
    expect(day.tasks.map((t) => t.metadata.id), ['a', 'b']);
    expect(() => day.tasks.clear(), throwsUnsupportedError);
    expect(() => day.events.clear(), throwsUnsupportedError);
    expect(() => day.habits.clear(), throwsUnsupportedError);
    expect(() => day.overdue.clear(), throwsUnsupportedError);
    expect(PersonalDayCalculator.compute(f.records(), f.now).completedToday, 0);
  });
}
