import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/personal/domain/personal_day.dart';
import 'package:tarteeb/features/personal/domain/personal_planner.dart';
import 'package:tarteeb/features/personal/domain/personal_schedule.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

DocumentMetadata meta(String id) => DocumentMetadata(id: id, ownerId: 'alice');
DateTime at(int minutes) => DateTime.utc(2028, 2, 29, 9, minutes);
CalendarDocument block(
  String id,
  int from,
  int to, {
  TaskMode mode = TaskMode.personal,
  bool archived = false,
  CalendarSource? source,
  String? sourceId,
}) => CalendarDocument(
  metadata: meta(id),
  title: id,
  mode: mode,
  archived: archived,
  startsAt: at(from),
  endsAt: at(to),
  timeZone: 'UTC',
  sourceType: source,
  sourceId: sourceId,
);

void main() {
  test('nested, identical and partial overlaps form stable pairs, excluding adjacent endpoints', () {
    final blocks = [
      block('right', 60, 90),
      block('outer', 0, 60),
      block('b', 10, 20),
      block('a', 10, 20),
      block('bridge', 50, 70),
    ];
    for (final values in [blocks, blocks.reversed]) {
      final schedule = PersonalSchedule([], blocks: values);
      final pairs = schedule.between(at(0), at(90));
      expect(pairs.map((c) => '${c.first.id}/${c.second.id}'), [
        'outer/a',
        'outer/b',
        'a/b',
        'outer/bridge',
        'bridge/right',
      ]);
      expect(pairs.last.start, at(60));
      expect(pairs.last.end, at(70));
      expect(() => pairs.clear(), throwsUnsupportedError);
    }
  });

  test('active timed records only, deadlines independent, linked overrides replace matching schedules', () {
    final records = PlanningRecords(
      ownerId: 'alice',
      timeZone: 'UTC',
      tasks: [
        TaskDocument(
          metadata: meta('task'),
          mode: TaskMode.personal,
          title: 'Task',
          startsAt: at(0),
          endsAt: at(60),
          dueDate: '2028-03-10',
        ),
        TaskDocument(
          metadata: meta('point'),
          mode: TaskMode.personal,
          title: 'Deadline',
          dueAt: at(10),
        ),
        TaskDocument(
          metadata: meta('done'),
          mode: TaskMode.personal,
          title: 'Done',
          startsAt: at(0),
          endsAt: at(60),
          status: TaskStatus.completed,
        ),
        TaskDocument(
          metadata: meta('old'),
          mode: TaskMode.personal,
          title: 'Old',
          startsAt: at(0),
          endsAt: at(60),
          archived: true,
        ),
      ],
      habits: [
        HabitDocument(
          metadata: meta('habit'),
          title: 'Habit',
          startDate: '2028-01-01',
          weekdays: [2],
          reminderMinute: 550,
          timeZone: 'UTC',
        ),
      ],
      calendar: [
        block('walk', 10, 20),
        block('campus', 0, 60, mode: TaskMode.campus),
        block('removed', 0, 60, archived: true),
        block('missing', 0, 60, source: CalendarSource.habit, sourceId: 'gone'),
        block(
          'done-link',
          0,
          60,
          source: CalendarSource.task,
          sourceId: 'done',
        ),
        block('explicit', 0, 15, source: CalendarSource.task, sourceId: 'task'),
        block(
          'habit-slot',
          20,
          30,
          source: CalendarSource.habit,
          sourceId: 'habit',
        ),
        block('read', 25, 40),
      ],
    );
    final schedule = PersonalSchedule.fromRecords(records);
    final pairs = schedule.between(at(0), at(60));
    expect(pairs.map((c) => '${c.first.title}/${c.second.title}'), [
      'explicit/walk',
      'habit-slot/read',
    ]);
    expect(pairs.first.end, at(15));
    expect(PersonalDayCalculator.compute(records, at(90)).conflicts.length, 2);
    expect(
      PersonalSchedule.fromRecords(
        PlanningRecords(
          ownerId: 'alice',
          timeZone: 'UTC',
          tasks: records.tasks,
          calendar: [records.calendar.first],
        ),
      ).between(at(0), at(60)).single.first.title,
      'Task',
    );
  });

  test('draft excludes its own saved interval even when moved, but not an unrelated same-ID event', () {
    final schedule = PersonalSchedule(
      [
        Task(
          id: 'same',
          title: 'Old',
          mode: TaskMode.personal,
          startsAt: at(0),
          endsAt: at(60),
        ),
      ],
      blocks: [block('same', 10, 20)],
    );
    final matches = schedule.forDraft(
      CalendarEntry(
        id: 'same',
        kind: CalendarEntryKind.task,
        title: 'New',
        at: at(15),
        until: at(25),
      ),
    );
    expect(matches.single.second.kind, CalendarEntryKind.calendar);
    expect(matches.single.start, at(15));
    expect(matches.single.end, at(20));
  });

  test('overnight intersection belongs only to occupied dates, including leap day and shifted zones', () {
    final blocks = [
      block('night', 14 * 60, 17 * 60),
      block('late', 14 * 60 + 30, 15 * 60),
    ];
    final schedule = PersonalSchedule([], blocks: blocks);
    final date = CalendarSelection(
      DateTime.utc(2028, 3, 1),
      view: CalendarView.day,
    );
    expect(schedule.forPeriod(date, 'UTC'), isEmpty);
    expect(schedule.forPeriod(date, 'Africa/Cairo'), hasLength(1));
    for (final view in CalendarView.values) {
      expect(
        schedule.forPeriod(CalendarSelection(at(0), view: view), 'UTC'),
        hasLength(1),
      );
    }
    final plan = PersonalPlanner.compute(
      [],
      CalendarSelection(at(0), view: CalendarView.week),
      'UTC',
      blocks: blocks,
    );
    expect(plan.days[1].conflicts, hasLength(1));
    expect(plan.days[2].conflicts, isEmpty);
  });

  test('a short DST day ends at the next civil midnight, even for a spanning event', () {
    final origin = DateTime.utc(2026, 3, 9, 4).difference(at(0)).inMinutes;
    final schedule = PersonalSchedule(
      [],
      blocks: [
        block('span', origin - 45, origin + 45),
        block('after', origin, origin + 20),
      ],
    );
    final date = CalendarSelection(
      DateTime.utc(2026, 3, 8),
      view: CalendarView.day,
    );
    expect(schedule.forPeriod(date, 'America/New_York'), isEmpty);
    expect(schedule.forPeriod(date.move(1)!, 'America/New_York'), hasLength(1));
  });
}
