import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/campus/domain/course_detail.dart';
import 'package:tarteeb/features/campus/domain/exam_form.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/course_details.dart';

void main() {
  final fixture = courseDetailsFixture();
  final course = fixture.courses.first;
  final meta = DocumentMetadata(
    id: 'exam-a',
    ownerId: 'alice',
    createdAt: courseNow,
    updatedAt: courseNow,
  );
  ExamForm form({
    String date = '2026-12-05',
    String time = '23:30',
    String duration = '90',
    String location = '  Hall A  ',
    String zone = 'Africa/Cairo',
  }) => ExamForm(
    date: date,
    time: time,
    duration: duration,
    location: location,
    zone: zone,
  );

  test('an exam needs an active same-owner course and a nonblank location', () {
    for (final invalid in [
      null,
      courseDetailsFixture(archived: true).courses.first,
      courseDetailsFixture(owner: 'bob').courses.first,
    ]) {
      expect(() => form().document(meta, invalid), throwsFormatException);
    }
    for (final place in ['   ', 'X' * 161]) {
      expect(form(location: place).errors, contains(ExamField.location));
    }
  });

  test(
    'invalid durations, wall times, rollover dates and DST gaps are rejected',
    () {
      for (final value in [
        '',
        '0',
        '-30',
        '3.5',
        '1e2',
        '0x60',
        'a',
        '9' * 100,
        '9999999999999',
      ]) {
        final draft = form(duration: value);
        expect(draft.errors, contains(ExamField.duration), reason: value);
        expect(() => draft.document(meta, course), throwsFormatException);
      }
      expect(form(date: '2027-02-29').errors, contains(ExamField.date));
      expect(form(time: '24:00').errors, contains(ExamField.time));
      expect(
        form(
          date: '2026-03-08',
          time: '02:30',
          zone: 'America/New_York',
        ).errors,
        contains(ExamField.time),
      );
      expect(
        form(date: '9999-12-31', time: '23:59', zone: 'UTC').errors,
        contains(ExamField.duration),
      );
      expect(form(duration: '1').errors, isEmpty);
    },
  );

  test('codec round-trips structured exams and rejects partial or inconsistent data', () {
    final exam = form().document(meta, course);
    expect(exam.links.single, (kind: DocumentKind.course, id: 'course-a'));
    expect(exam.startsAt, DateTime.utc(2026, 12, 5, 21, 30));
    expect(exam.endsAt, DateTime.utc(2026, 12, 5, 23));
    expect(exam.location, 'Hall A');
    const codec = DocumentCodecs.calendar;
    final wire = codec.toFirestore(exam);
    expect(codec.fromFirestore(meta.id, 'alice', wire).fields, exam.fields);
    expect(
      codec.fromJson(meta.id, 'alice', codec.toJson(exam)).fields,
      exam.fields,
    );
    for (final key in [
      'eventType',
      'sourceId',
      'durationMinutes',
      'location',
    ]) {
      expect(
        () => codec.fromFirestore(meta.id, 'alice', {...wire}..remove(key)),
        throwsFormatException,
      );
    }
    for (final patch in [
      {'sourceType': 'task'},
      {'sourceId': null},
      {'mode': 'personal'},
      {'location': ' '},
      {'eventType': 'other'},
      {'durationMinutes': 91},
      {'durationMinutes': 90.0},
      {'endsAt': exam.endsAt.add(const Duration(seconds: 1))},
    ]) {
      expect(
        () => PlanningDocument.fromFields(meta, exam.kind, {
          ...exam.fields,
          ...patch,
        }),
        throwsFormatException,
      );
    }
  });

  test('same-code courses, generic events and Personal stay separate across midnight', () {
    final exam = form().document(meta, course);
    final ordinary = CalendarDocument(
      metadata: DocumentMetadata(id: 'generic', ownerId: 'alice'),
      mode: TaskMode.campus,
      title: 'Exam',
      sourceType: CalendarSource.course,
      sourceId: 'course-a',
      timeZone: 'UTC',
      startsAt: courseNow,
      endsAt: courseNow.add(const Duration(minutes: 15)),
    );
    final records = PlanningRecords(
      ownerId: 'alice',
      timeZone: fixture.timeZone,
      courses: fixture.courses,
      calendar: [ordinary, exam],
    );
    final detail = CourseDetailCalculator.compute(
      records,
      'course-a',
      courseNow,
    )!;
    expect(detail.exams, [exam]);
    expect(detail.events.singleWhere((e) => e.id == meta.id).detail, 'Hall A');
    expect(
      CourseDetailCalculator.compute(records, 'course-b', courseNow)!.exams,
      isEmpty,
    );
    final week = CalendarSelection(courseNow, view: CalendarView.week);
    final days = CalendarCalculator.compute(
      records,
      TaskMode.campus,
      week,
    ).days;
    for (final day in days.skip(5)) {
      expect(day.entries.single.id, meta.id);
      expect(day.entries.single.detail, 'Hall A');
    }
    expect(
      CalendarCalculator.compute(records, TaskMode.personal, week).isEmpty,
      isTrue,
    );
  });
}
