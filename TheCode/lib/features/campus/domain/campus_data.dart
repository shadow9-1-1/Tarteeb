import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_records.dart';
import 'meeting_form.dart';

class CampusCourse {
  const CampusCourse(
    this.id,
    this.code,
    this.title,
    this.instructor,
    this.room,
  );
  final String id, code, title, instructor, room;
}

class CampusEvent {
  const CampusEvent(this.courseId, this.title, this.when, this.detail);
  final String courseId, title, when, detail;
}

/// The read-only sample uses the same minute and weekday representation as
/// saved meetings, without parsing the dashboard's display strings.
class CampusClass implements CampusEvent {
  const CampusClass(
    this.id,
    this.courseId,
    this.title,
    this.kind,
    this.weekday,
    this.start,
    this.end,
    this.detail,
  );
  final String id;
  @override
  final String courseId, title, detail;
  final MeetingKind kind;
  final int weekday, start, end;
  @override
  String get when => '${meetingTime(start)}–${meetingTime(end)}';
}

class CampusData {
  const CampusData({
    this.courses = const [],
    this.classes = const [],
    this.deadlines = const [],
  });
  final List<CampusCourse> courses;
  final List<CampusClass> classes;
  final List<CampusEvent> deadlines;

  PlanningRecords sampleExams() {
    final sample = sampleTimetable();
    final byId = {for (final c in sample.courses) c.metadata.id: c};
    return PlanningRecords(
      ownerId: sample.ownerId,
      timeZone: sample.timeZone,
      courses: sample.courses,
      calendar: [
        for (final (id, day, hour, minutes) in [
          ('software', 11, 11, 90),
          ('database', 13, 14, 120),
        ])
          if (byId[id] case final course?)
            CalendarDocument.exam(
              metadata: DocumentMetadata(
                id: 'exam-$id',
                ownerId: sample.ownerId,
              ),
              course: course,
              startsAt: DateTime.utc(2026, 11, day, hour),
              timeZone: sample.timeZone,
              durationMinutes: minutes,
              location: course.room,
            ),
      ],
    );
  }

  PlanningRecords sampleTimetable() {
    DocumentMetadata meta(String id) =>
        DocumentMetadata(id: id, ownerId: 'demo');
    final rooms = {for (final course in courses) course.id: course.room};
    return PlanningRecords(
      ownerId: 'demo',
      timeZone: 'UTC',
      courses: [
        for (final c in courses)
          CourseDocument(
            metadata: meta(c.id),
            code: c.code,
            title: c.title,
            term: 'Sample week',
            room: c.room,
          ),
      ],
      meetings: [
        for (final m in classes)
          MeetingDocument(
            metadata: meta(m.id),
            courseId: m.courseId,
            title: m.title,
            meetingKind: m.kind,
            weekday: m.weekday,
            startMinute: m.start,
            endMinute: m.end,
            room: rooms[m.courseId] ?? '',
            timeZone: 'UTC',
            validFrom: '2026-11-09',
            validUntil: '2026-11-15',
          ),
      ],
    );
  }
}

// Fixed sample week: independent of the device clock and backend.
const sampleCampus = CampusData(
  courses: [
    CampusCourse(
      'software',
      'SWAPD 402',
      'Software Application Development',
      'Dr. Salma Hassan',
      'Lab B-204',
    ),
    CampusCourse(
      'database',
      'CS 305',
      'Database Systems',
      'Dr. Omar Ali',
      'Room A-112',
    ),
    CampusCourse(
      'interaction',
      'CS 318',
      'Human–Computer Interaction',
      'Dr. Nour Adel',
      'Studio C-06',
    ),
  ],
  classes: [
    CampusClass(
      'workshop',
      'software',
      'Prototyping workshop',
      MeetingKind.lab,
      DateTime.wednesday,
      540,
      630,
      'Lab B-204 · Bring your project prototype',
    ),
    CampusClass(
      'lecture',
      'database',
      'Database Systems lecture',
      MeetingKind.lecture,
      DateTime.wednesday,
      720,
      810,
      'Room A-112 · Indexes and query planning',
    ),
    CampusClass(
      'studio',
      'interaction',
      'Usability testing studio',
      MeetingKind.tutorial,
      DateTime.wednesday,
      900,
      960,
      'Studio C-06 · Peer feedback session',
    ),
  ],
  deadlines: [
    CampusEvent(
      'software',
      'Phase 1 prototype',
      'Thu 12 Nov · 23:59',
      'Submit the working UI and a short demonstration.',
    ),
    CampusEvent(
      'database',
      'SQL practice set 4',
      'Fri 13 Nov · 18:00',
      'Joins, grouping and query optimization exercises.',
    ),
    CampusEvent(
      'interaction',
      'Usability reflection',
      'Sun 15 Nov · 20:00',
      'Summarize three observations from your peer session.',
    ),
  ],
);
