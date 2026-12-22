import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/campus/domain/schedule_conflicts.dart';
import 'package:tarteeb/features/personal/domain/personal_schedule.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/calendar/domain/free_intervals.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import 'calendar_test.dart' show meta, event, task;

void main() {
  DateTime at(int hour, [int minute = 0]) =>
      DateTime.utc(2026, 12, 3, hour, minute);
  CalendarEntry block(int a, int b) => CalendarEntry(
    id: '$a-$b',
    kind: CalendarEntryKind.calendar,
    title: 'Busy',
    at: at(a),
    until: at(b),
  );

  test('clips spanning events, merges nested, duplicate and touching intervals independent of order', () {
    final entries = [
      block(15, 27),
      block(-3, 9),
      block(11, 13),
      block(12, 13),
      block(10, 12),
      block(13, 14),
      block(10, 12),
    ];
    final expected = [
      (start: at(9), end: at(10)),
      (start: at(14), end: at(15)),
    ];
    expect(FreeIntervals.between(at(8), at(17), entries), expected);
    expect(FreeIntervals.between(at(8), at(17), entries.reversed), expected);
    expect(
      FreeIntervals.between(at(8), at(17), [block(7, 12), block(12, 18)]),
      isEmpty,
    );
    expect(FreeIntervals.between(at(8), at(17), [block(-1, 25)]), isEmpty);
    expect(
      () => FreeIntervals.between(at(8), at(8), []),
      throwsFormatException,
    );
  });

  test('empty day, adjacent appointments and reminders leave the full range available', () {
    final full = [(start: at(8), end: at(17))];
    expect(FreeIntervals.between(at(8), at(17), []), full);
    expect(
      FreeIntervals.between(at(8), at(17), [
        block(7, 8),
        block(17, 18),
        CalendarEntry(
          id: 'point',
          title: 'Reminder',
          kind: CalendarEntryKind.habit,
          at: at(10),
        ),
        const CalendarEntry(
          id: 'due',
          title: 'Due',
          kind: CalendarEntryKind.task,
          date: '2026-12-03',
        ),
      ]),
      full,
    );
  });

  test(
    'local date, end of day, spring gap and fall fold use actual elapsed time',
    () {
      TimeInterval window(String date, String from, String until) =>
          FreeIntervals.window(
            date: date,
            from: from,
            until: until,
            zone: 'America/New_York',
          );
      final spring = window('2026-03-08', '00:00', '24:00');
      expect(spring.start.toUtc(), DateTime.utc(2026, 3, 8, 5));
      expect(spring.end.difference(spring.start).inHours, 23);
      final fall = window('2026-11-01', '00:00', '24:00');
      expect(fall.end.difference(fall.start).inHours, 25);
      for (final (date, from, until) in [
        ('2026-03-08', '02:10', '04:00'),
        ('2026-02-29', '09:00', '14:00'),
        ('2026-01-01', '09:00', '08:00'),
        ('2026-01-01', '08:00', '08:00'),
        ('2026-01-01', '9:00', '12:00'),
        ('2026-01-01', '14:00', '24:01'),
      ]) {
        expect(() => window(date, from, until), throwsFormatException);
      }
    },
  );

  test('mode projections include recurring classes, scheduled work with deadlines and linked overrides', () {
    final records = PlanningRecords(
      ownerId: 'alice',
      timeZone: 'UTC',
      courses: [
        CourseDocument(
          metadata: meta('course'),
          code: 'C1',
          title: 'Course',
          term: 'Fall',
        ),
      ],
      meetings: [
        MeetingDocument(
          metadata: meta('class'),
          courseId: 'course',
          title: 'Lab',
          meetingKind: MeetingKind.lab,
          weekday: 4,
          startMinute: 660,
          endMinute: 720,
          timeZone: 'Africa/Cairo',
          validFrom: '2026-11-01',
          validUntil: '2026-12-03',
        ),
      ],
      tasks: [
        task('point', due: at(8, 30)),
        TaskDocument(
          metadata: meta('work'),
          mode: TaskMode.personal,
          title: 'Work',
          startsAt: at(9),
          endsAt: at(11),
          dueDate: '2026-12-04',
        ),
        for (final id in ['done', 'archived'])
          TaskDocument(
            metadata: meta(id),
            mode: TaskMode.personal,
            title: id,
            startsAt: at(8),
            endsAt: at(12),
            archived: id == 'archived',
            status: id == 'done' ? TaskStatus.completed : TaskStatus.toDo,
          ),
      ],
      calendar: [
        event('exam', at(10), at(11)),
        CalendarDocument(
          metadata: meta('override'),
          title: 'Shorter work',
          mode: TaskMode.personal,
          startsAt: at(9),
          endsAt: at(9, 30),
          timeZone: 'UTC',
          sourceType: CalendarSource.task,
          sourceId: 'work',
        ),
        CalendarDocument(
          metadata: meta('personal'),
          title: 'Walk',
          mode: TaskMode.personal,
          startsAt: at(11),
          endsAt: at(12),
          timeZone: 'UTC',
        ),
      ],
    );
    final campus = CampusSchedule(records);
    final personal = PersonalSchedule.fromRecords(records);
    expect(
      FreeIntervals.between(at(8), at(12), campus.between(at(8), at(12))),
      [(start: at(8), end: at(9)), (start: at(11), end: at(12))],
    );
    expect(campus.between(at(176), at(180)), isEmpty);
    expect(
      FreeIntervals.between(at(8), at(12), personal.occupied(at(8), at(12))),
      [(start: at(8), end: at(9)), (start: at(9, 30), end: at(11))],
    );
  });
}
