import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

DocumentMetadata meta(String id, [String owner = 'alice']) =>
    DocumentMetadata(id: id, ownerId: owner);
final now = DateTime.utc(2026, 12, 1, 12);
TaskDocument task(
  String id, {
  TaskMode mode = TaskMode.campus,
  DateTime? dueAt,
  String? dueDate,
  TaskStatus status = TaskStatus.toDo,
  bool archived = false,
  DateTime? startsAt,
  DateTime? endsAt,
}) => TaskDocument(
  metadata: meta(id),
  mode: mode,
  title: id,
  dueAt: dueAt,
  dueDate: dueDate,
  status: status,
  archived: archived,
  startsAt: startsAt,
  endsAt: endsAt,
);
CourseDocument course(String id, {bool archived = false}) => CourseDocument(
  metadata: meta(id),
  code: id,
  title: id,
  term: 'Fall',
  archived: archived,
);
MeetingDocument meeting(
  String id, {
  String courseId = 'course',
  String zone = 'UTC',
  int weekday = 2,
  int start = 660,
  int end = 780,
  String from = '2026-01-01',
  String until = '2026-12-31',
}) => MeetingDocument(
  metadata: meta(id),
  courseId: courseId,
  title: id,
  meetingKind: MeetingKind.lecture,
  weekday: weekday,
  startMinute: start,
  endMinute: end,
  timeZone: zone,
  validFrom: from,
  validUntil: until,
);
HabitDocument habit(
  String id, {
  int? minute,
  String zone = 'UTC',
  List<int> days = const [2],
  String start = '2026-01-01',
}) => HabitDocument(
  metadata: meta(id),
  title: id,
  weekdays: days,
  reminderMinute: minute,
  timeZone: zone,
  startDate: start,
);
CalendarDocument event(
  String id, {
  TaskMode mode = TaskMode.campus,
  DateTime? start,
  DateTime? end,
  CalendarSource? source,
  String? sourceId,
}) => CalendarDocument(
  metadata: meta(id),
  mode: mode,
  title: id,
  startsAt: start ?? now,
  endsAt: end ?? now.add(const Duration(hours: 1)),
  timeZone: 'UTC',
  sourceType: source,
  sourceId: sourceId,
);
DashboardRecords records({
  String zone = 'UTC',
  List<TaskDocument> tasks = const [],
  List<CourseDocument> courses = const [],
  List<MeetingDocument> meetings = const [],
  List<HabitDocument> habits = const [],
  List<CalendarDocument> calendar = const [],
  List<FocusDocument> focus = const [],
}) => DashboardRecords(
  ownerId: 'alice',
  timeZone: zone,
  tasks: tasks,
  courses: courses,
  meetings: meetings,
  habits: habits,
  calendar: calendar,
  focus: focus,
);

void main() {
  test('task input limits agree with persistent schema', () {
    expect(validateTaskTitle('  '), isNotNull);
    expect(validateTaskTitle('x' * 160), isNull);
    expect(validateTaskTitle('x' * 161), isNotNull);
    expect(validateTaskNotes('x' * 10000), isNull);
    expect(validateTaskNotes('x' * 10001), isNotNull);
  });
  test('counts include unscheduled work, exclude archived and other mode; completed has no deadline', () {
    final result = DashboardCalculator.compute(
      records(
        tasks: [
          task('unscheduled'),
          task('due', dueAt: now),
          task('late', dueAt: now.subtract(const Duration(seconds: 1))),
          task('finished', status: TaskStatus.completed, dueAt: now),
          task('archived', archived: true, dueAt: now),
          task('personal', mode: TaskMode.personal, dueAt: now),
        ],
      ),
      TaskMode.campus,
      now,
    );
    expect(
      (
        result.openTasks,
        result.completedTasks,
        result.dueToday,
        result.overdueTasks,
      ),
      (3, 1, 2, 1),
    );
    expect(result.upcoming.map((a) => a.id), ['due']);
  });
  test(
    'date-only deadlines stay upcoming all day and expire at profile midnight',
    () {
      final data = records(
        zone: 'Africa/Cairo',
        tasks: [
          task('today', dueDate: '2026-12-01'),
          task('old', dueDate: '2026-11-30'),
        ],
      );
      final before = DashboardCalculator.compute(
        data,
        TaskMode.campus,
        DateTime.utc(2026, 12, 1, 21, 59),
      );
      expect((before.dueToday, before.overdueTasks), (1, 1));
      expect(before.upcoming.single.allDay, true);
      final after = DashboardCalculator.compute(
        data,
        TaskMode.campus,
        DateTime.utc(2026, 12, 1, 22),
      );
      expect((after.dueToday, after.overdueTasks), (0, 2));
      expect(after.upcoming, isEmpty);
    },
  );
  test(
    'seven local calendar days exclude end boundary; ongoing intervals survive',
    () {
      final result = DashboardCalculator.compute(
        records(
          tasks: [
            task('boundary', dueAt: DateTime.utc(2026, 12, 8)),
            task('last', dueAt: DateTime.utc(2026, 12, 7, 23, 59)),
            task(
              'scheduled',
              startsAt: now.subtract(const Duration(minutes: 30)),
              endsAt: now.add(const Duration(minutes: 30)),
            ),
          ],
          calendar: [
            event(
              'ended',
              start: now.subtract(const Duration(hours: 1)),
              end: now,
            ),
            event('ongoing', start: now.subtract(const Duration(minutes: 1))),
          ],
        ),
        TaskMode.campus,
        now,
      );
      expect(result.upcoming.map((a) => a.id), [
        'scheduled',
        'ongoing',
        'last',
      ]);
    },
  );
  test(
    'courses and classes respect archive, course existence and validity dates',
    () {
      final data = records(
        courses: [course('course'), course('old', archived: true)],
        meetings: [
          meeting('live'),
          meeting('archived-course', courseId: 'old'),
          meeting('missing-course', courseId: 'missing'),
          meeting('expired', until: '2026-11-30'),
          meeting('future', from: '2026-12-09'),
        ],
      );
      final campus = DashboardCalculator.compute(data, TaskMode.campus, now);
      expect(campus.classes, 1);
      expect(campus.courses.single.metadata.id, 'course');
      expect(campus.upcoming.single.id, 'live');
      expect(
        DashboardCalculator.compute(data, TaskMode.personal, now).upcoming,
        isEmpty,
      );
    },
  );
  test(
    'habit today uses habit timezone; absent reminder does not invent activity',
    () {
      final result = DashboardCalculator.compute(
        records(
          habits: [
            habit('no-time'),
            habit('later', minute: 900),
            habit('future', start: '2026-12-10'),
            habit('tokyo', zone: 'Asia/Tokyo', days: [3]),
          ],
        ),
        TaskMode.personal,
        DateTime.utc(2026, 12, 1, 15),
      );
      expect(result.habitsToday, 3); // Tokyo is already Wednesday.
      expect(result.upcoming.map((a) => a.id), ['later']);
    },
  );
  test(
    'DST nonexistent wall times skipped; fall-back occurrence emitted once',
    () {
      final spring = DashboardCalculator.compute(
        records(
          courses: [course('course')],
          meetings: [
            meeting(
              'gap',
              zone: 'America/New_York',
              weekday: 7,
              start: 150,
              end: 210,
            ),
          ],
        ),
        TaskMode.campus,
        DateTime.utc(2026, 3, 8),
      );
      expect(spring.classes, 0);
      final fall = DashboardCalculator.compute(
        records(
          courses: [course('course')],
          meetings: [
            meeting(
              'fold',
              zone: 'America/New_York',
              weekday: 7,
              start: 90,
              end: 150,
            ),
          ],
        ),
        TaskMode.campus,
        DateTime.utc(2026, 11, 1),
      );
      expect(fall.classes, 1);
    },
  );
  test('linked calendar deduplicates same occurrence and hides completed/missing sources', () {
    final result = DashboardCalculator.compute(
      records(
        tasks: [
          task('due', dueAt: now),
          task('done', status: TaskStatus.completed),
        ],
        courses: [course('course')],
        calendar: [
          event('explicit', source: CalendarSource.task, sourceId: 'due'),
          event('done-event', source: CalendarSource.task, sourceId: 'done'),
          event(
            'missing-event',
            source: CalendarSource.task,
            sourceId: 'missing',
          ),
          event('course-a', source: CalendarSource.course, sourceId: 'course'),
          event('course-b', source: CalendarSource.course, sourceId: 'course'),
        ],
      ),
      TaskMode.campus,
      now,
    );
    expect(result.upcoming.map((a) => a.id), [
      'course-a',
      'course-b',
      'explicit',
    ]);
  });
  test('focus counts completed seconds on local ending day and floors total minutes', () {
    FocusDocument focus(
      String id,
      DateTime end,
      int seconds, {
      TaskMode mode = TaskMode.personal,
      bool archived = false,
    }) => FocusDocument(
      metadata: meta(id),
      mode: mode,
      archived: archived,
      startedAt: end.subtract(Duration(seconds: seconds)),
      endedAt: end,
      durationSeconds: seconds,
    );
    final result = DashboardCalculator.compute(
      records(
        zone: 'Africa/Cairo',
        focus: [
          focus('cross-midnight', DateTime.utc(2026, 11, 30, 22, 10), 1200),
          focus('fraction-a', now, 35),
          focus('fraction-b', now, 35),
          focus('yesterday', DateTime.utc(2026, 11, 30, 21), 600),
          focus('future', now.add(const Duration(hours: 1)), 600),
          focus('other', now, 600, mode: TaskMode.campus),
          focus('archived', now, 600, archived: true),
        ],
      ),
      TaskMode.personal,
      now,
    );
    expect(result.focusMinutes, 21);
  });
  test('stable ordering, all summary totals, immutable results and ownership validation', () {
    final source = [for (var i = 9; i >= 0; i--) task('task-$i', dueAt: now)];
    final data = records(tasks: source);
    source.clear();
    final result = DashboardCalculator.compute(data, TaskMode.campus, now);
    expect(result.openTasks, 10);
    expect(result.upcoming.length, 10);
    expect(result.upcoming.first.id, 'task-0');
    expect(() => result.upcoming.clear(), throwsUnsupportedError);
    expect(
      () => records(tasks: [task('same'), task('same')]),
      throwsFormatException,
    );
    expect(() => records(zone: 'Invalid/Zone'), throwsFormatException);
    expect(
      () => records(
        tasks: [
          TaskDocument(
            metadata: meta('secret', 'bob'),
            mode: TaskMode.campus,
            title: 'Secret',
          ),
        ],
      ),
      throwsFormatException,
    );
  });
  test('profile timezone override changes today without changing persisted instants', () {
    final data = records(
      tasks: [task('due', dueAt: DateTime.utc(2026, 12, 2, 1))],
    );
    final instant = DateTime.utc(2026, 12, 1, 23);
    expect(
      DashboardCalculator.compute(data, TaskMode.campus, instant).dueToday,
      0,
    );
    expect(
      DashboardCalculator.compute(
        data,
        TaskMode.campus,
        instant,
        timeZone: 'Africa/Cairo',
      ).dueToday,
      1,
    );
  });
}
