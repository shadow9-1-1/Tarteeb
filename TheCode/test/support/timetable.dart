import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';

final timetableNow = DateTime.utc(2026, 12, 2, 10);

List<PlanningDocument> timetableFixture(String owner) {
  DocumentMetadata meta(String id) => DocumentMetadata(id: id, ownerId: owner);
  MeetingDocument slot(
    String id,
    String title,
    String course,
    MeetingKind kind,
    int day,
    int minute,
    String room,
  ) => MeetingDocument(
    metadata: meta(id),
    courseId: course,
    title: title,
    meetingKind: kind,
    weekday: day,
    startMinute: minute,
    endMinute: minute + 60,
    room: room,
    timeZone: 'Africa/Cairo',
    validFrom: '2026-11-30',
    validUntil: '2026-12-13',
  );

  return [
    UserDocument(
      metadata: meta(owner),
      displayName: 'Student',
      timeZone: 'Africa/Cairo',
      defaultModeSelected: true,
    ),
    CourseDocument(
      metadata: meta('software'),
      code: 'CS402',
      title: 'App Development',
      term: 'Fall',
      color: '#167064',
    ),
    CourseDocument(
      metadata: meta('systems'),
      code: 'CS305',
      title: 'Database Systems',
      term: 'Fall',
      color: '#7E57C2',
    ),
    slot('lab-1', 'Index design', 'systems', MeetingKind.lab, 1, 840, 'Lab B'),
    slot(
      'lecture-1',
      'State management',
      'software',
      MeetingKind.lecture,
      1,
      540,
      'A101',
    ),
    slot(
      'tutorial-1',
      'Query plans',
      'systems',
      MeetingKind.tutorial,
      3,
      630,
      'C02',
    ),
    slot(
      'lab-2',
      'Project clinic',
      'software',
      MeetingKind.lab,
      7,
      600,
      'Lab A',
    ),
  ];
}
