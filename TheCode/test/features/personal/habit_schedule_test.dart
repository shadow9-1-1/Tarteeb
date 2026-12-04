import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/personal/application/habit_providers.dart';
import 'package:tarteeb/features/personal/data/in_memory_habit_repository.dart';
import 'package:tarteeb/features/personal/domain/habit_schedule.dart';
import 'package:tarteeb/features/personal/domain/personal_day.dart';
import 'package:tarteeb/features/shared/calendar/data/task_calendar_repository.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/reminders/application/reminder_controller.dart';
import 'package:tarteeb/features/shared/reminders/domain/reminder.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/reminders.dart';
import '../shared/calendar/calendar_repository_test.dart' show SnapshotCalendar;

HabitDocument habit({
  List<int> days = const [1, 3, 5],
  String start = '2026-12-01',
  String zone = 'UTC',
  String time = '09:15',
}) => HabitForm(
  title: ' Read ',
  weekdays: days,
  startDate: start,
  timeZone: zone,
  reminder: time,
).document(DocumentMetadata(id: 'habit', ownerId: 'alice'));

class PendingHabits extends InMemoryHabitRepository {
  PendingHabits() : super('alice');
  final gate = Completer<List<HabitDocument>>();
  @override
  Future<List<HabitDocument>> list(TaskMode mode) => gate.future;
}

void main() {
  test('offline calendar projects session habits in Personal only', () async {
    final repo = InMemoryHabitRepository('demo');
    await repo.create(
      HabitForm(
        title: 'Demo habit',
        weekdays: [5],
        startDate: '2026-12-01',
        timeZone: 'UTC',
        reminder: '09:15',
      ).document(repo.newMetadata()),
    );
    final calendar = TaskCalendarRepository(
      InMemoryTaskRepository([]),
      habits: repo,
    );
    final records = await calendar.read(TaskMode.personal);
    expect(records.habits.single.title, 'Demo habit');
    expect((await calendar.read(TaskMode.campus)).habits, isEmpty);
    expect(
      CalendarCalculator.compute(
        records,
        TaskMode.personal,
        CalendarSelection(DateTime.utc(2026, 12, 4), view: CalendarView.day),
      ).days.single.entries.single.title,
      'Demo habit',
    );
  });

  test('saved device reminders follow habit time changes and disappear on removed weekdays', () async {
    final repo = InMemoryHabitRepository('alice');
    await repo.create(habit());
    final devices = FakeNotifications(), intents = MemoryReminders();
    final controller = ReminderController(
      intents,
      devices,
      clock: () => DateTime.utc(2026, 12, 4, 6),
    );
    addTearDown(controller.dispose);
    await controller.configure(
      owner: 'alice',
      enabled: true,
      timeZone: 'UTC',
      sources: SnapshotCalendar(
        'alice',
        () async => PlanningRecords(
          ownerId: 'alice',
          timeZone: 'UTC',
          habits: await repo.list(TaskMode.personal),
        ),
      ),
    );
    const source = ReminderSource(
      mode: TaskMode.personal,
      kind: CalendarEntryKind.habit,
      id: 'habit',
      occurrenceDate: '2026-12-04',
    );
    expect(
      await controller.save(source, leadMinutes: 0, minuteOfDay: 0),
      isTrue,
    );
    expect(devices.alarms.values.single.$1, DateTime.utc(2026, 12, 4, 9, 15));
    final actions = HabitActions(repo, () async {
      await controller.sourceChanged(TaskMode.personal);
    });
    var current = (await repo.list(TaskMode.personal)).single;
    await actions.save(
      PlanningDocument.fromFields(current.metadata, DocumentKind.habit, {
        ...current.fields,
        'reminderMinute': 600,
      }) as HabitDocument,
      create: false,
    );
    expect(devices.alarms.values.single.$1, DateTime.utc(2026, 12, 4, 10));
    current = (await repo.list(TaskMode.personal)).single;
    await actions.save(
      PlanningDocument.fromFields(current.metadata, DocumentKind.habit, {
        ...current.fields,
        'weekdays': [2],
      }) as HabitDocument,
      create: false,
    );
    expect(devices.alarms, isEmpty);
    expect(controller.state.reminders, isEmpty);
  });

  TestWidgetsFlutterBinding.ensureInitialized();
  test('normalized frequencies and boundary reminder times share persisted weekday model', () {
    final value = habit(days: [5, 1, 3]);
    expect(value.title, 'Read');
    expect(value.weekdays, [1, 3, 5]);
    expect(value.reminderMinute, 555);
    expect(HabitSchedule.frequency(value), '3 days each week');
    expect(HabitSchedule.days(value), 'Mon, Wed, Fri');
    expect(
      HabitSchedule.frequency(habit(days: [1, 2, 3, 4, 5, 6, 7])),
      'Daily',
    );
    expect(habit(time: '00:00').reminderMinute, 0);
    expect(habit(time: '23:59').reminderMinute, 1439);
    expect(habit(time: '').reminderMinute, isNull);
    expect(() => value.weekdays.clear(), throwsUnsupportedError);
    final restored = PlanningDocument.fromFields(
      value.metadata,
      DocumentKind.habit,
      value.fields,
    ) as HabitDocument;
    expect(HabitSchedule.same(value, restored), isTrue);
  });
  test('empty/duplicate/out-of-range weekdays, malformed dates, times and zones rejected', () {
    for (final days in [
      <int>[],
      [1, 1],
      [0],
      [8],
    ]) {
      expect(() => habit(days: days), throwsFormatException);
    }
    for (final time in ['24:00', '9:15', '12:60', 'not a time']) {
      expect(() => habit(time: time), throwsFormatException);
    }
    expect(() => habit(start: '2026-02-29'), throwsFormatException);
    expect(() => habit(zone: 'Not/AZone'), throwsFormatException);
    expect(
      HabitForm(
        title: ' ',
        weekdays: [1],
        startDate: '2026-12-04',
        timeZone: 'UTC',
      ).errors[HabitField.title],
      isNotNull,
    );
    expect(
      HabitForm(
        title: 'x' * 161,
        weekdays: [1],
        startDate: '2026-12-04',
        timeZone: 'UTC',
      ).errors[HabitField.title],
      isNotNull,
    );
  });
  test('selected weekdays, future starts, leap days, local midnight and year limit', () {
    expect(
      HabitSchedule.next(habit(), DateTime.utc(2026, 12, 4)).map((d) => d.date),
      [
        '2026-12-04',
        '2026-12-07',
        '2026-12-09',
        '2026-12-11',
        '2026-12-14',
        '2026-12-16',
        '2026-12-18',
      ],
    );
    expect(
      HabitSchedule.next(
        habit(start: '2026-12-08'),
        DateTime.utc(2026, 12, 4),
      ).first.date,
      '2026-12-09',
    );
    expect(
      HabitSchedule.next(
        habit(days: [1, 2, 3, 4, 5, 6, 7], start: '2028-02-28'),
        DateTime.utc(2028, 2, 28),
        count: 3,
      ).map((d) => d.date),
      ['2028-02-28', '2028-02-29', '2028-03-01'],
    );
    expect(
      HabitSchedule.next(
        habit(days: [6], zone: 'Pacific/Kiritimati'),
        DateTime.utc(2026, 12, 4, 12),
      ).first.date,
      '2026-12-05',
    );
    expect(
      HabitSchedule.next(
        habit(days: [1, 2, 3, 4, 5, 6, 7], start: '9999-12-31'),
        DateTime.utc(9999, 12, 31),
      ).length,
      1,
    );
  });
  test(
    'DST gap retains habit date but skips reminder; fold is deterministic',
    () {
      final value = habit(
        days: [7],
        zone: 'America/New_York',
        start: '2026-03-01',
        time: '02:30',
      );
      final dates = HabitSchedule.next(
        value,
        DateTime.utc(2026, 3, 8, 5),
        count: 2,
      );
      expect(dates.first.date, '2026-03-08');
      expect(dates.first.skipped, isTrue);
      expect(dates.first.reminderAt, isNull);
      expect(dates.last.reminderAt, DateTime.utc(2026, 3, 15, 6, 30));
      final fold = habit(
        days: [7],
        zone: 'America/New_York',
        start: '2026-11-01',
        time: '01:30',
      );
      expect(
        HabitSchedule.next(fold, DateTime.utc(2026, 11, 1, 4)).first.reminderAt,
        DateTime.utc(2026, 11, 1, 5, 30),
      );
    },
  );
  test('dashboard and calendar display only expected habit dates; untimed habits remain daily actions', () {
    final value = habit(zone: 'Africa/Cairo');
    final records = PlanningRecords(
      ownerId: 'alice',
      timeZone: 'Africa/Cairo',
      habits: [value],
    );
    final week = CalendarCalculator.compute(
      records,
      TaskMode.personal,
      CalendarSelection(DateTime.utc(2026, 12, 4), view: CalendarView.week),
    );
    expect(week.days.where((d) => d.entries.isNotEmpty).map((d) => d.key), [
      '2026-12-02',
      '2026-12-04',
    ]);
    final day = PersonalDayCalculator.compute(
      records,
      DateTime.utc(2026, 12, 4, 6),
    );
    expect(
      day.habits.single.reminderAt!.toUtc(),
      DateTime.utc(2026, 12, 4, 7, 15),
    );
    expect(
      PersonalDayCalculator.compute(
        records,
        DateTime.utc(2026, 12, 5, 6),
      ).habits,
      isEmpty,
    );
    final untimed = PlanningRecords(
      ownerId: 'alice',
      timeZone: 'UTC',
      habits: [habit(time: '')],
    );
    expect(
      PersonalDayCalculator.compute(
        untimed,
        DateTime.utc(2026, 12, 4),
      ).habits.length,
      1,
    );
    expect(
      CalendarCalculator.compute(
        untimed,
        TaskMode.personal,
        CalendarSelection(DateTime.utc(2026, 12, 4), view: CalendarView.day),
      ).isEmpty,
      isTrue,
    );
  });
  test(
    'owner-scoped persistence, idempotent retries, stale edits and archival',
    () async {
      final repo = InMemoryHabitRepository('alice');
      var changes = 0;
      final actions = HabitActions(repo, () async {
        changes++;
      });
      final value = habit();
      await actions.save(value, create: true);
      await actions.save(value, create: true);
      expect((await repo.list(TaskMode.personal)).length, 1);
      expect(await repo.list(TaskMode.campus), isEmpty);
      final current = (await repo.list(TaskMode.personal)).single;
      final edited = PlanningDocument.fromFields(
        current.metadata,
        DocumentKind.habit,
        {
          ...current.fields,
          'weekdays': [2],
          'reminderMinute': 600,
        },
      ) as HabitDocument;
      await actions.save(edited, create: false);
      await actions.save(edited, create: false);
      await expectLater(
        actions.save(current, create: false),
        throwsA(
          isA<RepositoryFailure>().having(
            (e) => e.kind,
            'kind',
            FailureKind.conflict,
          ),
        ),
      );
      final saved = (await repo.list(TaskMode.personal)).single;
      final archive = PlanningDocument.fromFields(
        saved.metadata,
        DocumentKind.habit,
        {...saved.fields, 'archived': true},
      ) as HabitDocument;
      await actions.save(archive, create: false);
      expect(await repo.list(TaskMode.personal), isEmpty);
      expect(HabitSchedule.next(archive, DateTime.utc(2026, 12, 4)), isEmpty);
      expect(changes, 5);
      await expectLater(
        InMemoryHabitRepository('bob').create(value),
        throwsA(isA<RepositoryFailure>()),
      );
    },
  );
  test('provider replacement drops a late previous-owner result', () async {
    final old = PendingHabits();
    final next = InMemoryHabitRepository('bob');
    final container = ProviderContainer(
      overrides: [personalHabitRepositoryProvider.overrideWithValue(old)],
    );
    addTearDown(container.dispose);
    container.listen(personalHabitsProvider, (_, _) {});
    container.updateOverrides([
      personalHabitRepositoryProvider.overrideWithValue(next),
    ]);
    await container.pump();
    old.gate.complete([habit()]);
    expect(await container.read(personalHabitsProvider.future), isEmpty);
  });
}
