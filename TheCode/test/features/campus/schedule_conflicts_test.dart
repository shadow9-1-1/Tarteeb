import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/campus/domain/schedule_conflicts.dart';
import 'package:tarteeb/features/campus/domain/timetable.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/timetable.dart';

void main() {
  final courses = timetableFixture('alice')
      .whereType<CourseDocument>()
      .toList();
  DocumentMetadata meta(String id) =>
      DocumentMetadata(id: id, ownerId: 'alice');
  final monday = DateTime.utc(2026, 12, 7, 9);
  DateTime at(int offset) => monday.add(Duration(minutes: offset));
  MeetingDocument meeting(
    String id, {
    int day = 1,
    int start = 540,
    int end = 600,
    String course = 'software',
    String zone = 'UTC',
    String from = '2026-11-30',
    String until = '2026-12-14',
    bool archived = false,
  }) => MeetingDocument(
    metadata: meta(id),
    courseId: course,
    title: 'Lecture',
    meetingKind: MeetingKind.lecture,
    weekday: day,
    startMinute: start,
    endMinute: end,
    validFrom: from,
    validUntil: until,
    timeZone: zone,
    archived: archived,
  );
  CalendarDocument event(
    String id,
    int start,
    int end, {
    String? override,
    TaskMode mode = TaskMode.campus,
    bool archived = false,
  }) => CalendarDocument(
    metadata: meta(id),
    mode: mode,
    title: id,
    startsAt: at(start),
    endsAt: at(end),
    timeZone: 'UTC',
    archived: archived,
    sourceType: override == null ? null : CalendarSource.meeting,
    sourceId: override,
  );
  PlanningRecords records({
    List<MeetingDocument> meetings = const [],
    List<CalendarDocument> calendar = const [],
    List<TaskDocument> tasks = const [],
  }) => PlanningRecords(
    ownerId: 'alice',
    timeZone: 'UTC',
    courses: courses,
    meetings: meetings,
    calendar: calendar,
    tasks: tasks,
  );

  test(
    'term bounds, adjacency, identical titles, same course and edit identity',
    () {
      final saved = meeting('a', from: '2026-12-14');
      final schedule = CampusSchedule(records(meetings: [saved]));
      expect(schedule.forMeeting(saved), isEmpty);
      expect(schedule.forMeeting(meeting('b', start: 600, end: 640)), isEmpty);
      expect(schedule.forMeeting(meeting('b', until: '2026-12-13')), isEmpty);
      final match = schedule
          .forMeeting(meeting('b', start: 570, end: 630))
          .single;
      expect(match.start.toUtc(), DateTime.utc(2026, 12, 14, 9, 30));
      expect(match.end.toUtc(), DateTime.utc(2026, 12, 14, 10));
      expect(match.second.id, 'a');
      expect(
        schedule.forMeeting(meeting('b', course: 'systems')),
        hasLength(1),
      );
    },
  );

  test('finds all pairs inside a containing interval without counting adjacent blocks', () {
    final data = records(
      calendar: [
        event('long', 0, 120),
        event('a', 0, 30),
        event('b', 30, 60),
        event('c', 40, 55),
      ],
    );
    final conflicts = Timetable.compute(data, monday).conflicts;
    expect(conflicts.map((c) => c.start), [at(0), at(30), at(40), at(40)]);
    expect(conflicts.map((c) => c.end), [at(30), at(60), at(55), at(55)]);
    expect(
      Timetable.compute(data, monday.add(const Duration(days: 7))).conflicts,
      isEmpty,
    );
  });

  test(
    'a meeting override replaces the original even for a shorter interval',
    () {
      final data = records(
        meetings: [meeting('a')],
        calendar: [
          event('shorter', 0, 15, override: 'a'),
          event('next', 15, 40),
        ],
      );
      expect(Timetable.compute(data, monday).conflicts, isEmpty);
      final check = CampusSchedule(data);
      expect(
        check.forMeeting(
          meeting(
            'edit',
            start: 580,
            end: 590,
            from: '2026-12-07',
            until: '2026-12-07',
          ),
        ),
        isEmpty,
      );
      expect(
        check
            .forInterval(
              CalendarEntry(
                id: 'draft',
                kind: CalendarEntryKind.task,
                title: 'New',
                at: at(10),
                until: at(15),
              ),
            )
            .single
            .second
            .id,
        'shorter',
      );
    },
  );

  test(
    'compare instants across zones and skip missing spring-forward occurrences',
    () {
      final cairo = meeting(
        'cairo',
        zone: 'Africa/Cairo',
        start: 660,
        end: 720,
      );
      final saved = CampusSchedule(records(meetings: [cairo]));
      expect(
        saved.forMeeting(meeting('utc')).single.start.toUtc(),
        DateTime.utc(2026, 11, 30, 9),
      );
      final gap = meeting(
        'gap',
        zone: 'America/New_York',
        day: 7,
        start: 150,
        end: 210,
        from: '2026-03-08',
        until: '2026-03-08',
      );
      final inUtc = meeting(
        'utc',
        day: 7,
        start: 360,
        end: 480,
        from: '2026-03-08',
        until: '2026-03-08',
      );
      expect(
        CampusSchedule(records(meetings: [gap])).forMeeting(inUtc),
        isEmpty,
      );
    },
  );

  test('an interval spanning midnight appears once, including a task with a deadline', () {
    final data = records(
      calendar: [event('late', 850, 970)],
      tasks: [
        TaskDocument(
          metadata: meta('timed'),
          mode: TaskMode.campus,
          title: 'Timed',
          dueDate: '2026-12-15',
          startsAt: at(865),
          endsAt: at(960),
        ),
      ],
    );
    final conflict = Timetable.compute(data, monday).conflicts.single;
    expect(conflict.start, at(865));
    expect(conflict.end, at(960));
  });

  test('exams and study sessions conflict with a meeting and each other', () {
    final data = records(
      meetings: [meeting('a')],
      calendar: [
        CalendarDocument.exam(
          metadata: meta('exam'),
          course: courses.first,
          startsAt: at(10),
          timeZone: 'UTC',
          durationMinutes: 45,
          location: 'Hall',
        ),
        CalendarDocument.studySession(
          metadata: meta('plan'),
          course: courses.last,
          startsAt: at(35),
          timeZone: 'UTC',
          durationMinutes: 30,
        ),
      ],
    );
    expect(Timetable.compute(data, monday).conflicts, hasLength(3));
    final draft = CalendarEntry(
      id: 'exam',
      kind: CalendarEntryKind.calendar,
      title: 'Exam',
      at: at(60),
      until: at(90),
    );
    expect(CampusSchedule(data).forInterval(draft).single.second.id, 'plan');
  });

  test('ignore other modes, archived and orphaned sources, deadlines and finished tasks', () {
    final data = records(
      meetings: [
        meeting('a'),
        meeting('b', archived: true),
        meeting('orphan', course: 'gone'),
      ],
      calendar: [
        event('old', 0, 60, archived: true),
        event('private', 0, 60, mode: TaskMode.personal),
        event('invalid', 0, 60, override: 'b'),
      ],
      tasks: [
        TaskDocument(
          metadata: meta('deadline'),
          mode: TaskMode.campus,
          title: 'Due',
          dueAt: monday,
        ),
        TaskDocument(
          metadata: meta('done'),
          mode: TaskMode.campus,
          title: 'Done',
          startsAt: monday,
          endsAt: at(45),
          status: TaskStatus.completed,
        ),
        TaskDocument(
          metadata: meta('private'),
          mode: TaskMode.personal,
          title: 'Private',
          startsAt: monday,
          endsAt: at(45),
        ),
      ],
    );
    expect(Timetable.compute(data, monday).conflicts, isEmpty);
  });
}
