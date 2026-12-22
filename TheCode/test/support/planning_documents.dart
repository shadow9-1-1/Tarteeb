import 'package:tarteeb/features/shared/planning/data/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

/// Fictional records in dependency order; safe to create in a demo emulator.
List<PlanningDocument> sampleDocuments(String uid, {bool resolved = true}) {
  final now = DateTime.utc(2026, 11, 29, 8, 0, 0, 123, 456);
  DocumentMetadata meta(String id) => DocumentMetadata(
    id: id,
    ownerId: uid,
    createdAt: resolved ? now : null,
    updatedAt: resolved ? now : null,
  );
  return [
    UserDocument(
      metadata: meta(uid),
      displayName: 'Sample Student',
      timeZone: 'Africa/Cairo',
    ),
    CourseDocument(
      metadata: meta('course-1'),
      code: 'SWAPD402',
      title: 'App Development',
      term: '2026 Fall',
      credits: 3,
    ),
    TaskDocument(
      metadata: meta('task-1'),
      mode: TaskMode.campus,
      title: 'Prepare schema',
      notes: 'Fictional fixture',
      priority: TaskPriority.high,
      courseId: 'course-1',
      dueAt: DateTime.utc(2026, 12, 3, 20),
      tags: const ['project'],
      estimatedMinutes: 45,
    ),
    MeetingDocument(
      metadata: meta('meeting-1'),
      courseId: 'course-1',
      title: 'Lab',
      meetingKind: MeetingKind.lab,
      weekday: 1,
      startMinute: 540,
      endMinute: 630,
      timeZone: 'Africa/Cairo',
      validFrom: '2026-09-01',
      validUntil: '2026-12-31',
    ),
    HabitDocument(
      metadata: meta('habit-1'),
      title: 'Read',
      weekdays: const [1, 3, 5],
      reminderMinute: 1200,
      timeZone: 'Africa/Cairo',
      startDate: '2026-11-29',
    ),
    FocusDocument(
      metadata: meta('focus-1'),
      mode: TaskMode.campus,
      startedAt: now,
      endedAt: now.add(const Duration(minutes: 30)),
      durationSeconds: 1500,
      taskId: 'task-1',
    ),
    CalendarDocument(
      metadata: meta('event-1'),
      mode: TaskMode.campus,
      title: 'Study block',
      startsAt: now,
      endsAt: now.add(const Duration(hours: 1)),
      timeZone: 'Africa/Cairo',
      sourceType: CalendarSource.task,
      sourceId: 'task-1',
    ),
    TaskDocument(
      metadata: meta('personal-task'),
      mode: TaskMode.personal,
      title: 'Groceries',
      dueDate: '2026-12-01',
    ),
    FocusDocument(
      metadata: meta('personal-focus'),
      mode: TaskMode.personal,
      startedAt: now,
      endedAt: now.add(const Duration(minutes: 20)),
      durationSeconds: 1200,
      taskId: 'personal-task',
    ),
    CalendarDocument(
      metadata: meta('personal-event'),
      mode: TaskMode.personal,
      title: 'Reading',
      startsAt: now,
      endsAt: now.add(const Duration(minutes: 15)),
      timeZone: 'Africa/Cairo',
      sourceType: CalendarSource.habit,
      sourceId: 'habit-1',
    ),
    ProjectDocument(metadata: meta('project-1'), title: 'Home improvements'),
    QuickNoteDocument(metadata: meta('note-1'), body: 'Try the new trail'),
    RoutineDocument(
      metadata: meta('routine-1'),
      title: 'Wake up',
      type: RoutineType.morning,
      progressDate: '2026-11-29',
      steps: TaskChecklist(const [
        ChecklistItem(id: 'water', title: 'Drink water'),
      ]),
    ),
    GoalDocument(
      metadata: meta('goal-1'),
      title: 'Read a novel',
      description: 'Finish a book this winter.',
      targetDate: '2026-12-31',
      milestones: TaskChecklist(const [
        ChecklistItem(id: 'choose', title: 'Choose a book', isCompleted: true),
        ChecklistItem(id: 'read', title: 'Finish reading'),
      ]),
    ),
    CourseResourceDocument(
      metadata: meta('resource-1'),
      courseId: 'course-1',
      url: 'https://example.org/reading',
      notes: 'Read chapter 2',
    ),
  ];
}
