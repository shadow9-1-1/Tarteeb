import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/personal/domain/habit_completion.dart';
import 'package:tarteeb/features/personal/domain/habit_performance.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/summary/domain/productivity_summary.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  DocumentMetadata meta(String id) =>
      DocumentMetadata(ownerId: 'alice', id: id);
  HabitDocument habit(
    String id, {
    String start = '2028-02-26',
    String zone = 'UTC',
    List<int> days = LocalRepeat.daily,
    bool archived = false,
  }) => HabitDocument(
    metadata: meta(id),
    title: id,
    startDate: start,
    timeZone: zone,
    weekdays: days,
    archived: archived,
  );
  HabitCompletion check(
    String id,
    String date, {
    bool done = true,
    String owner = 'alice',
  }) => HabitCompletion(
    ownerId: owner,
    habitId: id,
    date: date,
    timeZone: 'UTC',
    completed: done,
  );

  test(
    'FR-P14 uses scheduled days, current weekdays, local today and unique logs',
    () {
      final report = HabitPerformance.compute(
        ownerId: 'alice',
        range: const SummaryRange('2028-02-01', '2028-03-31'),
        now: DateTime.utc(2028, 2, 29, 16),
        habits: [
          habit('Walk', zone: 'Asia/Tokyo'),
          habit('Read', days: [DateTime.tuesday]),
          habit('Later', start: '2028-03-01'),
          habit('Archived', archived: true),
        ],
        logs: {
          'Walk': [
            check('Walk', '2028-02-25'),
            check('Walk', '2028-02-26'),
            check('Walk', '2028-02-26'),
            check('Walk', '2028-02-28', done: false),
            check('Walk', '2028-03-01'),
            check('Walk', '2028-03-02'),
          ],
          'Read': [check('Read', '2028-02-28'), check('Read', '2028-02-29')],
          'Archived': [check('Archived', '2028-02-29')],
        },
      );
      expect(report.rows.map((r) => r.habit.title), ['Read', 'Walk']);
      expect(report.rows.map((r) => r.scheduled), [1, 5]);
      expect(report.rows.map((r) => r.completed), [1, 2]);
      expect(report.completed, 3);
      expect(report.scheduled, 6);
      expect(report.percent, 50);
    },
  );
  test('no scheduled days differs from a zero rate and invalid owner logs fail closed', () {
    HabitPerformance calculate(
      SummaryRange range, {
      List<HabitCompletion> logs = const [],
    }) => HabitPerformance.compute(
      ownerId: 'alice',
      range: range,
      now: DateTime.utc(2028, 3, 10),
      habits: [
        habit('Read', days: [DateTime.tuesday]),
      ],
      logs: {'Read': logs},
    );
    expect(
      calculate(const SummaryRange('2028-02-26', '2028-02-28')).percent,
      isNull,
    );
    const range = SummaryRange('2028-02-29', '2028-03-07');
    expect(calculate(range).scheduled, 2);
    expect(calculate(range).percent, 0);
    expect(
      calculate(
        range,
        logs: [
          check('Read', '2028-03-07'),
          check('Read', '2028-03-07', done: false),
        ],
      ).completed,
      0,
    );
    expect(
      () => calculate(range, logs: [check('Read', '2028-03-07', owner: 'bob')]),
      throwsFormatException,
    );
    expect(
      () => calculate(const SummaryRange('2028-03-01', '2028-02-29')),
      throwsFormatException,
    );
  });
  test('spring and fall clock changes still count exactly one habit day per local date', () {
    for (final pair in [(3, 8), (11, 1)]) {
      final end = DateTime.utc(2026, pair.$1, pair.$2 + 1, 4, 0);
      final r = HabitPerformance.compute(
        ownerId: 'alice',
        habits: [habit('Run', start: '2026-01-01', zone: 'America/New_York')],
        range: SummaryRange('2026-01-01', SummaryRange.dateKey(end)),
        now: end,
        logs: const {},
      );
      expect(
        r.scheduled,
        end.difference(DateTime.utc(2026)).inDays + (pair.$1 == 3 ? 1 : 0),
      );
    }
  });
  test('repeat history counts each saved date once while timestamps follow profile midnight', () {
    final end = DateTime.utc(2028, 2, 29, 22);
    final items = SummaryRecords(
      ownerId: 'alice',
      mode: TaskMode.personal,
      timeZone: 'Africa/Cairo',
      tasks: [
        Task(
          id: 'daily',
          title: 'Daily',
          mode: TaskMode.personal,
          dueDate: '2028-02-29',
          status: TaskStatus.completed,
          completedAt: end.subtract(const Duration(seconds: 3)),
          repeat: TaskRepeat(
            RepeatFrequency.daily,
            '2028-02-26',
            completed: ['2028-02-26', '2028-02-28', '2028-02-29'],
          ),
        ),
        Task(
          id: 'normal',
          title: 'One time',
          mode: TaskMode.personal,
          status: TaskStatus.completed,
          completedAt: end,
        ),
        const Task(
          id: 'legacy',
          title: 'Undated',
          mode: TaskMode.personal,
          status: TaskStatus.completed,
        ),
      ],
      sessions: [
        for (final (id, at) in [
          ('a', end.subtract(const Duration(seconds: 1))),
          ('b', end),
        ])
          FocusDocument(
            metadata: meta(id),
            mode: TaskMode.personal,
            startedAt: at.subtract(const Duration(hours: 2)),
            endedAt: at,
            durationSeconds: 125,
          ),
      ],
    );
    final result = ProductivitySummary.compute(
      items,
      const SummaryRange('2028-02-28', '2028-02-29'),
    );
    expect(result.completedTasks.map((t) => t.dueDate), [
      '2028-02-29',
      '2028-02-28',
    ]);
    expect(result.focusTimeLabel, '0h 2m 5s');
    expect(result.undatedCompletedTasks, 1);
    final next = ProductivitySummary.compute(
      items,
      const SummaryRange('2028-03-01', '2028-03-01'),
    );
    expect(next.completedTasks.single.id, 'normal');
    expect(next.focusSessions.single.metadata.id, 'b');
  });
}
