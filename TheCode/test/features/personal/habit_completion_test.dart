import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/personal/application/habit_completion_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_habit_completion_repository.dart';
import 'package:tarteeb/features/personal/data/in_memory_habit_repository.dart';
import 'package:tarteeb/features/personal/domain/habit_completion.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import 'habit_schedule_test.dart' show habit;

HabitCompletion log(
  String date, {
  bool completed = true,
  String owner = 'alice',
}) => HabitCompletion(
  ownerId: owner,
  habitId: 'habit',
  date: date,
  timeZone: 'UTC',
  completed: completed,
);

class DelayedCompletions extends InMemoryHabitCompletionRepository {
  DelayedCompletions(super.habits);
  final gate = Completer<List<HabitCompletion>>();
  @override
  Future<List<HabitCompletion>> list(String habitId) => gate.future;
}

void main() {
  test(
    'streak counts scheduled dates, ignores rest days and leaves today open',
    () {
      final h = habit(start: '2026-11-30'); // Mon/Wed/Fri
      final records = [log('2026-11-30'), log('2026-12-02')];
      expect(HabitProgress.streak(h, records, DateTime.utc(2026, 12, 3)), 2);
      expect(
        HabitProgress.streak(h, records, DateTime.utc(2026, 12, 4, 23, 59)),
        2,
      );
      expect(HabitProgress.streak(h, records, DateTime.utc(2026, 12, 5)), 0);
      records.add(log('2026-12-04'));
      expect(HabitProgress.streak(h, records, DateTime.utc(2026, 12, 5)), 3);
      expect(
        HabitProgress.streak(h, [log('2026-12-04')], DateTime.utc(2026, 12, 5)),
        1,
      );
      expect(
        HabitProgress.streak(h, [
          ...records,
          log('2026-12-04'),
        ], DateTime.utc(2026, 12, 5)),
        3,
      );
    },
  );
  test(
    'daily and once-weekly schedules, leap days, starts and missing history',
    () {
      final daily = habit(days: [1, 2, 3, 4, 5, 6, 7], start: '2028-02-28');
      expect(
        HabitProgress.streak(daily, [
          log('2028-02-28'),
          log('2028-02-29'),
        ], DateTime.utc(2028, 3, 1)),
        2,
      );
      expect(HabitProgress.streak(daily, [], DateTime.utc(2028, 2, 27)), 0);
      final weekly = habit(days: [1], start: '2026-11-23');
      expect(
        HabitProgress.streak(weekly, [
          log('2026-11-23'),
          log('2026-11-30'),
        ], DateTime.utc(2026, 12, 6)),
        2,
      );
      expect(
        HabitProgress.streak(weekly, [
          log('2026-11-23'),
          log('2026-11-30'),
        ], DateTime.utc(2026, 12, 8)),
        0,
      );
      expect(
        HabitProgress.streak(habit(start: '0001-01-01', days: [1]), [
          log('0001-01-01'),
        ], DateTime.utc(1)),
        1,
      );
    },
  );
  test('local midnight and daylight saving use local calendar dates, not 24-hour intervals', () {
    final cairo = habit(start: '2026-11-30', zone: 'Africa/Cairo');
    expect(
      HabitProgress.today(cairo, DateTime.utc(2026, 12, 4, 22)),
      '2026-12-05',
    );
    expect(
      HabitProgress.streak(cairo, [
        log('2026-12-02'),
      ], DateTime.utc(2026, 12, 4, 21, 59)),
      1,
    );
    expect(
      HabitProgress.streak(cairo, [
        log('2026-12-02'),
      ], DateTime.utc(2026, 12, 4, 22)),
      0,
    );
    final dst = habit(
      days: [1, 2, 3, 4, 5, 6, 7],
      start: '2026-03-07',
      zone: 'America/New_York',
      time: '02:30',
    );
    expect(
      HabitProgress.streak(dst, [
        log('2026-03-07'),
        log('2026-03-08'),
      ], DateTime.utc(2026, 3, 9, 4)),
      2,
    );
    expect(
      HabitProgress.dateError(dst, '2026-03-08', DateTime.utc(2026, 3, 8, 12)),
      isNull,
    );
    expect(
      HabitProgress.today(
        habit(zone: 'Pacific/Kiritimati'),
        DateTime.utc(2026, 12, 4, 12),
      ),
      '2026-12-05',
    );
  });
  test('validation and schedule edits retain logs but count only current scheduled dates', () {
    final h = habit();
    final now = DateTime.utc(2026, 12, 4);
    for (final date in [
      '2026-02-30',
      '2026-11-30',
      '2026-12-03',
      '2026-12-07',
    ]) {
      expect(HabitProgress.dateError(h, date, now), isNotNull);
    }
    expect(HabitProgress.dateError(h, '2026-12-02', now), isNull);
    expect(
      HabitProgress.streak(h, [
        log('2026-12-02', completed: false),
        log('2026-12-04', owner: 'bob'),
      ], now),
      0,
    );
    expect(
      HabitProgress.streak(habit(days: [2, 4]), [
        log('2026-12-02'),
        log('2026-12-04'),
      ], now),
      0,
    );
    expect(() => log('2026-02-30'), throwsFormatException);
  });
  test('concurrent retries keep one record; undo/recomplete reuses date and archive rejects', () async {
    final habits = InMemoryHabitRepository('alice');
    await habits.create(habit());
    final h = (await habits.list(TaskMode.personal)).single;
    final repo = InMemoryHabitCompletionRepository(habits);
    final now = DateTime.utc(2026, 12, 4);
    await Future.wait(
      List.generate(
        8,
        (_) => repo.setCompleted(h, '2026-12-04', true, now: now),
      ),
    );
    expect((await repo.list('habit')).length, 1);
    await repo.setCompleted(h, '2026-12-04', false, now: now);
    expect((await repo.list('habit')).single.completed, false);
    await repo.setCompleted(h, '2026-12-04', true, now: now);
    expect((await repo.list('habit')).single.completed, true);
    final snapshot = await repo.list('habit');
    expect(() => snapshot.clear(), throwsUnsupportedError);
    for (final date in ['2026-12-03', '2026-12-07', '2026-11-30']) {
      await expectLater(
        repo.setCompleted(h, date, true, now: now),
        throwsA(isA<RepositoryFailure>()),
      );
    }
    await expectLater(
      InMemoryHabitCompletionRepository(InMemoryHabitRepository('bob'))
          .setCompleted(h, '2026-12-04', true, now: now),
      throwsA(isA<RepositoryFailure>()),
    );
    await habits.update(
      PlanningDocument.fromFields(h.metadata, DocumentKind.habit, {
        ...h.fields,
        'archived': true,
      }) as HabitDocument,
    );
    await expectLater(
      repo.setCompleted(h, '2026-12-02', true, now: now),
      throwsA(
        isA<RepositoryFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.conflict,
        ),
      ),
    );
    final archived = (await habits.fetch('habit', TaskMode.personal))!;
    await expectLater(
      repo.setCompleted(archived, '2026-12-02', true, now: now),
      throwsA(isA<RepositoryFailure>()),
    );
  });
  test(
    'late previous-owner load cannot enter the new account provider',
    () async {
      final old = DelayedCompletions(InMemoryHabitRepository('alice'));
      final next = InMemoryHabitCompletionRepository(
        InMemoryHabitRepository('bob'),
      );
      final container = ProviderContainer(
        overrides: [habitCompletionRepositoryProvider.overrideWithValue(old)],
      );
      addTearDown(container.dispose);
      container.listen(habitCompletionsProvider('habit'), (_, _) {});
      container.updateOverrides([
        habitCompletionRepositoryProvider.overrideWithValue(next),
      ]);
      await container.pump();
      old.gate.complete([log('2026-12-04')]);
      expect(
        await container.read(habitCompletionsProvider('habit').future),
        isEmpty,
      );
    },
  );
}
