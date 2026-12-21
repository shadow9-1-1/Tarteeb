import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/features/campus/domain/timetable.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/timetable.dart';

void main() {
  final data = timetableFixture('alice');
  final courses = data.whereType<CourseDocument>().toList();
  final meetings = data.whereType<MeetingDocument>().toList();
  DocumentMetadata meta(String id) =>
      DocumentMetadata(id: id, ownerId: 'alice');
  MeetingDocument slot(
    String id, {
    String course = 'software',
    int day = 1,
    int start = 540,
    int end = 600,
    bool archived = false,
    String zone = 'UTC',
  }) => MeetingDocument(
    metadata: meta(id),
    courseId: course,
    title: 'Same title',
    meetingKind: MeetingKind.lab,
    weekday: day,
    startMinute: start,
    endMinute: end,
    timeZone: zone,
    archived: archived,
    validFrom: '2026-01-01',
    validUntil: '2026-12-31',
  );

  test('Monday to Sunday includes earlier classes, inclusive term bounds and chronological groups', () {
    final records = PlanningRecords(
      ownerId: 'alice',
      timeZone: 'Africa/Cairo',
      courses: courses,
      meetings: meetings,
    );
    final table = Timetable.compute(records, timetableNow);
    expect(table.days.map((d) => d.date.weekday), [1, 2, 3, 4, 5, 6, 7]);
    expect(table.days.first.date, DateTime.utc(2026, 11, 30));
    expect(table.days.first.entries.map((e) => e.course.metadata.id), [
      'software',
      'systems',
    ]);
    expect(table.days.map((day) => day.entries.length), [2, 0, 1, 0, 0, 0, 1]);
    expect(
      table.days[2].entries.single.meeting.meetingKind,
      MeetingKind.tutorial,
    );
    expect(
      Timetable.compute(
        records,
        timetableNow,
        week: DateTime.utc(2026, 12, 13),
      ).days.last.entries.single.meeting.room,
      'Lab A',
    );
    for (final day in [
      DateTime.utc(2026, 11, 29),
      DateTime.utc(2026, 12, 14),
    ]) {
      expect(
        Timetable.compute(records, timetableNow, week: day).isEmpty,
        isTrue,
      );
    }
  });

  test('simultaneous classes have stable ID order, overrides replace only their linked occurrence', () {
    final monday = DateTime.utc(2026, 11, 30, 9);
    CalendarDocument block(
      String id,
      String? meeting, {
      TaskMode mode = TaskMode.campus,
    }) => CalendarDocument(
      metadata: meta(id),
      mode: mode,
      title: id,
      startsAt: monday,
      endsAt: monday.add(const Duration(minutes: 45)),
      timeZone: 'UTC',
      sourceType: meeting == null ? null : CalendarSource.meeting,
      sourceId: meeting,
    );
    final table = Timetable.compute(
      PlanningRecords(
        ownerId: 'alice',
        timeZone: 'UTC',
        courses: [
          ...courses,
          CourseDocument(
            metadata: meta('closed'),
            code: 'CS402',
            title: 'Archived',
            term: 'Fall',
            archived: true,
          ),
        ],
        meetings: [
          slot('z'),
          slot('a', course: 'systems'),
          slot('old', archived: true),
          slot('missing', course: 'none'),
          slot('hidden', course: 'closed'),
          slot('next', start: 600, end: 660),
        ],
        tasks: [
          TaskDocument(
            metadata: meta('task'),
            mode: TaskMode.campus,
            title: 'Assignment',
            dueAt: monday,
            courseId: 'software',
          ),
        ],
        calendar: [
          block('override', 'z'),
          block('unlinked', null),
          block('private', null, mode: TaskMode.personal),
          block('orphan', 'none'),
          block('archived', 'hidden'),
        ],
      ),
      timetableNow,
    );
    final day = table.days.first;
    expect(day.entries.map((e) => e.meeting.metadata.id), ['a', 'z', 'next']);
    expect(day.entries[1].occurrence.title, 'override');
    expect(day.entries[1].hoursOn(day.date), '09:00–09:45');
    expect(() => day.entries.clear(), throwsUnsupportedError);
  });

  test('uses the account week and splits midnight crossings without a phantom next-day class', () {
    final records = PlanningRecords(
      ownerId: 'alice',
      timeZone: 'UTC',
      courses: courses,
      meetings: [
        slot('late', day: 7, start: 1290, end: 1350),
        slot('midnight', day: 7, start: 1260, end: 1320),
      ],
    );
    final instant = DateTime.utc(2026, 12, 6, 22, 15);
    final utc = Timetable.compute(records, instant);
    expect(utc.days.last.entries.length, 2);
    final cairo = Timetable.compute(records, instant, timeZone: 'Africa/Cairo');
    expect(cairo.today, DateTime.utc(2026, 12, 7));
    final monday = cairo.days.first;
    expect(monday.entries.single.hoursOn(monday.date), '00:00–00:30');
    final sunday = Timetable.compute(
      records,
      instant,
      week: DateTime.utc(2026, 12, 6),
      timeZone: 'Africa/Cairo',
    ).days.last;
    expect(sunday.entries.last.hoursOn(sunday.date), '23:30–24:00');
  });

  test('skips DST gaps in the saved zone, then resumes the following week', () {
    final records = PlanningRecords(
      ownerId: 'alice',
      timeZone: 'UTC',
      courses: courses,
      meetings: [
        slot('gap', zone: 'America/New_York', day: 7, start: 150, end: 210),
      ],
    );
    expect(
      Timetable.compute(records, DateTime.utc(2026, 3, 8)).isEmpty,
      isTrue,
    );
    expect(
      Timetable.compute(records, DateTime.utc(2026, 3, 15)).days.last.entries,
      hasLength(1),
    );
  });

  test('restored links keep only a valid Campus week and navigation respects year limits', () {
    expect(
      AppRoutes.destination('/campus/classes?week=2027-01-01&other=1'),
      '/campus/classes?week=2026-12-28',
    );
    expect(
      AppRoutes.destination('/campus/classes?week=2026-02-29'),
      '/campus/classes',
    );
    expect(AppRoutes.destination('/personal/classes'), isNull);
    final records = PlanningRecords(ownerId: 'alice', timeZone: 'UTC');
    expect(
      Timetable.compute(
        records,
        timetableNow,
        week: DateTime.utc(1),
      ).week.move(-1),
      isNull,
    );
    final last = Timetable.compute(
      records,
      timetableNow,
      week: DateTime.utc(9999, 12, 31),
    );
    expect(last.week.move(1), isNull);
    expect(last.days.last.date.year, 9999);
  });
}
