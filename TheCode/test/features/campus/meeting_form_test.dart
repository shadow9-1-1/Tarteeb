import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/campus/domain/course_detail.dart';
import 'package:tarteeb/features/campus/domain/meeting_form.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/course_details.dart';

void main() {
  final fixture = courseDetailsFixture();
  final course = fixture.courses.first;
  final meta = DocumentMetadata(
    id: 'slot',
    ownerId: 'alice',
    createdAt: courseNow,
    updatedAt: courseNow,
  );
  MeetingForm draft({
    MeetingKind kind = MeetingKind.lab,
    int day = 7,
    String start = '09:15',
    String end = '10:30',
    String from = '2026-12-06',
    String until = '2026-12-13',
    String room = ' A101 ',
  }) => MeetingForm(
    kind: kind,
    weekday: day,
    start: start,
    end: end,
    from: from,
    until: until,
    room: room,
  );

  test('all three types round-trip as Campus slots with the stable owner and course IDs', () {
    for (final kind in MeetingKind.values) {
      final meeting = draft(kind: kind).document(meta, course, 'Africa/Cairo');
      final codec = DocumentCodecs.meetings;
      final saved = codec.fromFirestore(
        meta.id,
        meta.ownerId,
        codec.toFirestore(meeting),
      );
      expect(saved.metadata.id, 'slot');
      expect(saved.metadata.ownerId, 'alice');
      expect(saved.mode, TaskMode.campus);
      expect(saved.courseId, 'course-a');
      expect(saved.meetingKind, kind);
      expect(saved.weekday, 7);
      expect(saved.startMinute, 555);
      expect(saved.endMinute, 630);
      expect(saved.room, 'A101');
      expect(saved.timeZone, 'Africa/Cairo');
      expect(saved.validFrom, '2026-12-06');
      expect(saved.validUntil, '2026-12-13');
    }
  });

  test('rejects bad weekdays, times, impossible dates and ranges without a meeting', () {
    for (final form in [
      draft(day: 0),
      draft(day: 8),
      draft(start: '24:00'),
      draft(end: '24:01'),
      draft(start: '09:60'),
      draft(start: ''),
      draft(end: '09:15'),
      draft(end: '09:14'),
      draft(from: '2026-02-29'),
      draft(until: '2026-12-05'),
      draft(until: ''),
      draft(day: 1, until: '2026-12-06'),
      draft(room: 'a' * 81),
    ]) {
      expect(form.errors, isNotEmpty);
      expect(() => form.document(meta, course, 'UTC'), throwsFormatException);
    }
    expect(
      draft(
        start: '23:59',
        end: '24:00',
        until: '2026-12-06',
      ).document(meta, course, 'UTC').endMinute,
      1440,
    );
    expect(meetingTime(1440), '24:00');
  });

  test('rejects another owner or an archived course', () {
    for (final invalid in [
      courseDetailsFixture(owner: 'bob'),
      courseDetailsFixture(archived: true),
    ]) {
      expect(
        () => draft().document(meta, invalid.courses.first, 'UTC'),
        throwsFormatException,
      );
    }
  });

  test('full schedule is independent of the event window and includes both term boundaries', () {
    final meeting = draft().document(meta, course, 'Africa/Cairo');
    final records = PlanningRecords(
      ownerId: 'alice',
      timeZone: 'UTC',
      courses: fixture.courses,
      meetings: [
        meeting,
        ...fixture.meetings,
        PlanningDocument.fromFields(
          DocumentMetadata(id: 'hidden', ownerId: 'alice'),
          meeting.kind,
          {...meeting.fields, 'archived': true},
        ) as MeetingDocument,
      ],
    );
    CourseDetail detail(int day) => CourseDetailCalculator.compute(
      records,
      'course-a',
      DateTime.utc(2026, 12, day),
    )!;
    expect(detail(20).meetings.map((m) => m.metadata.id), ['lecture', 'slot']);
    for (final day in [6, 13, 20]) {
      final dates = detail(day).events
          .where((event) => event.id == 'slot')
          .map((event) => event.at.toUtc());
      expect(dates, [if (day != 20) DateTime.utc(2026, 12, day, 7, 15)]);
    }
  });
}
