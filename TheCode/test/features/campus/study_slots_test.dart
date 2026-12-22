import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/features/campus/domain/study_slots.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  final now = DateTime.utc(2027, 1, 4, 7);
  DocumentMetadata meta(String id) =>
      DocumentMetadata(id: id, ownerId: 'alice');
  final course = CourseDocument(
    metadata: meta('course'),
    code: 'CS402',
    title: 'Systems',
    term: 'Spring',
    credits: 3,
  );
  DateTime at(int hour, [int minute = 0, int second = 0]) =>
      DateTime.utc(2027, 1, 4, hour, minute, second);
  CalendarDocument block(
    String id,
    DateTime start,
    DateTime end, {
    TaskMode mode = TaskMode.campus,
    bool archived = false,
  }) => CalendarDocument(
    metadata: meta(id),
    mode: mode,
    title: id,
    timeZone: 'UTC',
    startsAt: start,
    endsAt: end,
    archived: archived,
  );
  PlanningRecords records({
    String zone = 'UTC',
    List<CalendarDocument> calendar = const [],
    List<TaskDocument> tasks = const [],
    List<MeetingDocument> meetings = const [],
  }) => PlanningRecords(
    ownerId: 'alice',
    timeZone: zone,
    courses: [course],
    calendar: calendar,
    meetings: meetings,
    tasks: tasks,
  );

  test('fits exact gaps, merges overlaps and honours recurring, exam, study and task intervals', () {
    final data = records(
      meetings: [
        MeetingDocument(
          metadata: meta('class'),
          courseId: 'course',
          title: 'Lab',
          meetingKind: MeetingKind.lab,
          weekday: 1,
          startMinute: 600,
          endMinute: 660,
          timeZone: 'Africa/Cairo',
          validFrom: '2027-01-04',
          validUntil: '2027-01-04',
        ),
      ],
      calendar: [
        CalendarDocument.studySession(
          metadata: meta('study'),
          course: course,
          startsAt: at(11),
          durationMinutes: 45,
          timeZone: 'UTC',
        ),
        block('nested', at(9, 40), at(9, 45)),
        CalendarDocument.exam(
          metadata: meta('exam'),
          course: course,
          startsAt: at(9, 30),
          timeZone: 'UTC',
          durationMinutes: 60,
          location: 'Hall',
        ),
        block('overlap', at(10, 20), at(11, 20)),
        block('personal', at(9), at(16), mode: TaskMode.personal),
        block('archived', at(9), at(16), archived: true),
      ],
      tasks: [
        TaskDocument(
          metadata: meta('task'),
          title: 'Read',
          mode: TaskMode.campus,
          startsAt: at(12),
          endsAt: at(13, 0, 1),
        ),
        TaskDocument(
          metadata: meta('deadline'),
          title: 'Submit',
          mode: TaskMode.campus,
          dueAt: at(9, 10),
        ),
      ],
    );
    final slots = const StudyWindow(minutes: '30').suggest(data, now);
    expect(slots.take(3).map((s) => s.start.toUtc()), [
      at(9),
      at(13, 1),
      at(32),
    ]);
    expect(slots.first.end.toUtc(), at(9, 30));
    expect(slots, hasLength(8));
  });

  test('overnight and week-long blocks leave no stale or partial slots', () {
    const window = StudyWindow(from: '08:00', until: '08:25');
    final spanning = block('overnight', at(-1), at(32, 1));
    expect(
      window.suggest(records(calendar: [spanning]), now).first.start.toUtc(),
      at(56),
    );
    expect(
      window.suggest(records(calendar: [block('full', now, at(180))]), now),
      isEmpty,
    );
    expect(window.suggest(records(), at(8)).first.start.toUtc(), at(32));
    expect(
      const StudyWindow().suggest(records(), at(8, 5, 59)).first.start.toUtc(),
      at(8, 6),
    );
  });

  test(
    'uses the account date, skips DST gaps and preserves 25 elapsed minutes',
    () {
      final data = records(zone: 'America/New_York');
      final slots = const StudyWindow(
        from: '02:10',
        until: '04:00',
      ).suggest(data, DateTime.utc(2026, 3, 8, 4, 55));
      expect(slots.first.start.toUtc(), DateTime.utc(2026, 3, 8, 7));
      expect(slots.first.end.toUtc(), DateTime.utc(2026, 3, 8, 7, 25));
      expect(slots.last.start.day, 13);
      expect(
        const StudyWindow(
          from: '23:35',
          until: '24:00',
        ).suggest(records(), now).first.end.toUtc(),
        at(24),
      );
    },
  );

  test('rejects invalid hours, reversed windows and unsupported lengths', () {
    for (final w in const [
      StudyWindow(from: '8:00'),
      StudyWindow(until: '24:01'),
      StudyWindow(from: '20:00'),
      StudyWindow(minutes: '181'),
      StudyWindow(minutes: '0'),
      StudyWindow(minutes: '1.5'),
      StudyWindow(until: '08:20'),
    ]) {
      expect(w.error, isNotNull);
      expect(() => w.suggest(records(), now), throwsFormatException);
    }
  });

  test('only Campus restores a safe course link', () {
    const path = '/campus/study-slots';
    expect(
      AppRoutes.destination('$path?course=course-1&other=2'),
      '$path?course=course-1',
    );
    expect(AppRoutes.destination('$path?course=a/b'), path);
    expect(AppRoutes.destination('/personal/study-slots'), isNull);
  });
}
