import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/personal/domain/habit_schedule.dart';
import 'package:tarteeb/features/personal/domain/personal_day.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/reminders/domain/reminder.dart';
import 'package:tarteeb/features/shared/tasks/application/task_actions.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  const personal = TaskMode.personal;
  DocumentMetadata meta(String id) =>
      DocumentMetadata(id: id, ownerId: 'alice');
  TaskDocument series(String start, RepeatFrequency frequency) => TaskDocument(
    metadata: meta('task'),
    mode: personal,
    title: 'Read',
    dueDate: start,
    repeat: TaskRepeat(frequency, start),
  );
  HabitDocument habit(String start, int minute, List<int> days) =>
      HabitDocument(
        metadata: meta('walk'),
        title: 'Walk',
        weekdays: days,
        timeZone: 'America/New_York',
        startDate: start,
        reminderMinute: minute,
      );
  PlanningRecords records(
    TaskDocument task, {
    HabitDocument? walk,
    String zone = 'America/New_York',
  }) => PlanningRecords(
    ownerId: 'alice',
    timeZone: zone,
    tasks: [task],
    habits: [?walk],
  );

  test(
    'FR-P12 local date boundaries, leap day and an exclusive window end',
    () {
      final daily = TaskRepeat(RepeatFrequency.daily, '2028-02-28');
      expect(
        daily.schedule.between(DateTime.utc(2028, 2), DateTime.utc(2028, 3, 2)),
        ['2028-02-28', '2028-02-29', '2028-03-01'],
      );
      final weekly = TaskRepeat(RepeatFrequency.weekly, '2027-12-30');
      expect(
        weekly.schedule.between(
          DateTime.utc(2027, 12, 28),
          DateTime.utc(2028, 1, 13),
        ),
        ['2027-12-30', '2028-01-06'],
      );
      expect(weekly.activeDate('2027-01-01'), weekly.start);
      expect(weekly.activeDate('2028-01-05'), weekly.start);
      expect(weekly.activeDate('2028-01-06'), '2028-01-06');
      expect(
        TaskRepeat(
          RepeatFrequency.daily,
          '9999-12-31',
        ).schedule.between(DateTime.utc(9999, 12), DateTime.utc(10000)),
        ['9999-12-31'],
      );
    },
  );

  test('invalid, off-schedule, duplicate and Campus rules fail closed', () {
    final task = series('2028-02-29', RepeatFrequency.weekly);
    for (final patch in <Map<String, Object?>>[
      {'mode': 'campus'},
      {'dueDate': null},
      {'dueDate': '2028-03-01'},
      {'repeat': null},
      {
        'repeat': {...task.repeat!.toFields(), 'frequency': 'monthly'},
      },
      {
        'repeat': {...task.repeat!.toFields(), 'start': '2027-02-29'},
      },
      {
        'repeat': {
          ...task.repeat!.toFields(),
          'completed': ['2028-03-07', '2028-03-07'],
        },
      },
      {
        'repeat': {
          ...task.repeat!.toFields(),
          'completed': ['2028-03-01'],
        },
      },
    ]) {
      expect(
        () => PlanningDocument.fromFields(task.metadata, task.kind, {
          ...task.fields,
          ...patch,
        }),
        throwsFormatException,
      );
    }
  });

  test('seven distinct daily deadlines across a spring gap, with no invented reminder', () {
    final walk = habit('2026-03-02', 150, LocalRepeat.daily);
    final r = records(series('2026-03-02', RepeatFrequency.daily), walk: walk);
    final now = DateTime.utc(2026, 3, 2, 5);
    final next = HabitSchedule.next(walk, now);
    expect(next.last.date, '2026-03-08');
    expect(next.last.skipped, isTrue);
    expect(next.last.reminderAt, isNull);
    for (var i = 0; i < 2; i++) {
      final week = CalendarCalculator.compute(
        r,
        personal,
        CalendarSelection(now, view: CalendarView.week),
      );
      final entries = week.days.expand((day) => day.entries);
      expect(
        entries.where((e) => e.kind == CalendarEntryKind.task),
        hasLength(7),
      );
      expect(
        entries.where((e) => e.kind == CalendarEntryKind.habit),
        hasLength(6),
      );
      expect(entries.map((e) => e.identity).toSet(), hasLength(13));
      final dash = DashboardCalculator.compute(r, personal, now);
      expect(dash.upcoming.map((e) => e.identity).toSet(), hasLength(13));
      expect(dash.dueToday, 1);
      expect(dash.openTasks, 1);
    }
    final gap = PersonalDayCalculator.compute(r, DateTime.utc(2026, 3, 8, 13));
    expect(gap.tasks.single.dueDate, '2026-03-08');
    expect(gap.habits.single.reminderAt, isNull);
  });

  test(
    'weekly task and habit appear once during both sides of the fall fold',
    () {
      final walk = habit('2026-10-25', 90, [DateTime.sunday]);
      final r = records(
        series('2026-10-25', RepeatFrequency.weekly),
        walk: walk,
      );
      for (final hour in [5, 6]) {
        final now = DateTime.utc(2026, 11, 1, hour, 30);
        final day = PersonalDayCalculator.compute(r, now);
        expect(day.tasks.single.dueDate, '2026-11-01');
        expect(day.habits.single.date, '2026-11-01');
        final page = CalendarCalculator.compute(
          r,
          personal,
          CalendarSelection(now, view: CalendarView.day),
        );
        final entries = page.days.single.entries;
        expect(entries, hasLength(2));
        expect(
          entries.last.at!.toUtc(),
          HabitSchedule.next(walk, now).first.reminderAt,
        );
        expect(
          entries.last.at!.isAtSameMomentAs(DateTime.utc(2026, 11, 1, 5, 30)),
          isTrue,
        );
        expect(
          CalendarCalculator.compute(
            r,
            TaskMode.campus,
            CalendarSelection(now),
          ).isEmpty,
          isTrue,
        );
      }
    },
  );

  test('profile midnight rolls over separately from habit local midnight', () {
    final r = records(
      series('2026-12-31', RepeatFrequency.daily),
      zone: 'Asia/Tokyo',
      walk: habit('2026-12-31', 600, LocalRepeat.daily),
    );
    final now = DateTime.utc(2026, 12, 31, 15);
    final day = PersonalDayCalculator.compute(r, now);
    expect(day.tasks.single.dueDate, '2027-01-01');
    expect(day.habits.single.date, '2026-12-31');
    expect(day.overdue, isEmpty);
    final previous = PersonalDayCalculator.compute(
      r,
      now.subtract(const Duration(microseconds: 1)),
    );
    expect(previous.tasks.single.dueDate, '2026-12-31');
  });

  test('completion, reopening and checklists are scoped to one date and keep the same task ID', () async {
    final repo = InMemoryTaskRepository([]);
    final actions = TaskActions(repo, (_) {});
    final item = await actions.save(
      mode: personal,
      title: 'Read',
      notes: '',
      priority: TaskPriority.normal,
      status: TaskStatus.toDo,
      repeat: RepeatFrequency.daily,
      dueDate: '2028-02-29',
      checklist: TaskChecklist(const [
        ChecklistItem(id: 'one', title: 'Chapter'),
      ]),
    );
    final checked = await actions.setChecklistItem(item, 'one', true);
    final done = await actions.setStatus(checked, TaskStatus.completed);
    expect(done.repeat!.completed, {'2028-02-29'});
    final tomorrow = done.onDay('2028-03-01');
    expect(tomorrow.isCompleted, isFalse);
    expect(tomorrow.checklist.completed, 0);
    final again = await actions.setStatus(tomorrow, TaskStatus.completed);
    expect(again.repeat!.completed, {'2028-02-29', '2028-03-01'});
    await expectLater(
      actions.setStatus(done, TaskStatus.toDo),
      throwsA(isA<RepositoryFailure>()),
    );
    final reopened = await actions.setStatus(again, TaskStatus.toDo);
    expect(reopened.repeat!.completed, {'2028-02-29'});
    expect((await repo.fetchTasks(personal)).single.id, item.id);
    final doc = TaskDocument(
      metadata: meta(item.id),
      mode: personal,
      title: item.title,
      dueDate: reopened.dueDate,
      repeat: reopened.repeat,
    );
    final r = records(doc);
    ReminderTarget? target(String date) => ReminderTargets.resolve(
      ReminderSource(
        mode: personal,
        id: item.id,
        kind: CalendarEntryKind.task,
        occurrenceDate: date,
      ),
      r,
    );
    expect(target('2028-02-29'), isNull);
    expect(target('2028-03-02')!.date, '2028-03-02');
    final dashboard = DashboardCalculator.compute(
      r,
      personal,
      DateTime.utc(2028, 2, 29, 14),
    );
    expect(dashboard.dueToday, 0);
    expect(dashboard.upcoming, hasLength(6));
  });
}
