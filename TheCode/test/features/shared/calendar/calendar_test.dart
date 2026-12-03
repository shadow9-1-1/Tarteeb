import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/calendar/domain/calendar.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

DocumentMetadata meta(String id) => DocumentMetadata(id: id, ownerId: 'alice');
TaskDocument task(
  String id, {
  String? date,
  DateTime? due,
  TaskMode mode = TaskMode.campus,
  bool archived = false,
  TaskStatus status = TaskStatus.toDo,
}) => TaskDocument(
  metadata: meta(id),
  mode: mode,
  title: id,
  dueDate: date,
  dueAt: due,
  archived: archived,
  status: status,
);
CalendarDocument event(
  String id,
  DateTime start,
  DateTime end, {
  CalendarSource? source,
  String? sourceId,
}) => CalendarDocument(
  metadata: meta(id),
  mode: TaskMode.campus,
  title: id,
  startsAt: start,
  endsAt: end,
  timeZone: 'UTC',
  sourceType: source,
  sourceId: sourceId,
);
Map<String, List<String>> identities(CalendarPage page) => {
  for (final day in page.days)
    day.key: day.entries.map((e) => e.identity).toList(),
};

void main() {
  test(
    'day/week/month contain identical eligible occurrences on each date',
    () {
      final records = PlanningRecords(
        ownerId: 'alice',
        timeZone: 'UTC',
        tasks: [
          task('deadline', date: '2026-12-03'),
          task('instant', due: DateTime.utc(2026, 12, 3, 9)),
          task('other-mode', date: '2026-12-03', mode: TaskMode.personal),
          task('archived', date: '2026-12-03', archived: true),
          task('done', date: '2026-12-03', status: TaskStatus.completed),
          task('undated'),
          TaskDocument(
            metadata: meta('scheduled'),
            mode: TaskMode.campus,
            title: 'scheduled',
            startsAt: DateTime.utc(2026, 12, 2, 23),
            endsAt: DateTime.utc(2026, 12, 3, 1),
          ),
        ],
        calendar: [
          event(
            'overnight',
            DateTime.utc(2026, 12, 2, 22),
            DateTime.utc(2026, 12, 3, 2),
          ),
          event(
            'midnight-end',
            DateTime.utc(2026, 12, 2, 20),
            DateTime.utc(2026, 12, 3),
          ),
          event(
            'hidden-linked',
            DateTime.utc(2026, 12, 3, 9),
            DateTime.utc(2026, 12, 3, 10),
            source: CalendarSource.task,
            sourceId: 'done',
          ),
          event(
            'missing-linked',
            DateTime.utc(2026, 12, 3, 9),
            DateTime.utc(2026, 12, 3, 10),
            source: CalendarSource.task,
            sourceId: 'missing',
          ),
        ],
      );
      final monthly = CalendarCalculator.compute(
        records,
        TaskMode.campus,
        CalendarSelection(DateTime.utc(2026, 12, 3)),
      );
      final weekly = CalendarCalculator.compute(
        records,
        TaskMode.campus,
        CalendarSelection(DateTime.utc(2026, 12, 3), view: CalendarView.week),
      );
      final daily = CalendarCalculator.compute(
        records,
        TaskMode.campus,
        CalendarSelection(DateTime.utc(2026, 12, 3), view: CalendarView.day),
      );
      for (final day in weekly.days.where((d) => d.date.month == 12)) {
        expect(identities(weekly)[day.key], identities(monthly)[day.key]);
      }
      expect(
        identities(daily)['2026-12-03'],
        identities(monthly)['2026-12-03'],
      );
      expect(daily.days.single.entries.map((e) => e.id), [
        'deadline',
        'overnight',
        'scheduled',
        'instant',
      ]);
      expect(() => daily.days.single.entries.clear(), throwsUnsupportedError);
    },
  );

  test('time zone changes move instants but never the saved deadline date', () {
    final records = PlanningRecords(
      ownerId: 'alice',
      timeZone: 'UTC',
      tasks: [
        task('date', date: '2026-12-03'),
        task('time', due: DateTime.utc(2026, 12, 3, 0, 30)),
      ],
    );
    for (final view in CalendarView.values) {
      final selection = CalendarSelection(
        DateTime.utc(2026, 12, 3),
        view: view,
      );
      for (final zone in [
        'Pacific/Honolulu',
        'Pacific/Kiritimati',
        'Africa/Cairo',
      ]) {
        final page = CalendarCalculator.compute(
          records,
          TaskMode.campus,
          selection,
          timeZone: zone,
        );
        expect(
          page.days
              .singleWhere((d) => d.key == '2026-12-03')
              .entries
              .where((e) => e.id == 'date'),
          hasLength(1),
        );
      }
    }
    final west = CalendarCalculator.compute(
      records,
      TaskMode.campus,
      CalendarSelection(DateTime.utc(2026, 12, 2), view: CalendarView.day),
      timeZone: 'Pacific/Honolulu',
    );
    expect(west.days.single.entries.single.id, 'time');
    expect(records.tasks.first.dueDate, '2026-12-03');
  });

  test('recurrences respect source time zone, validity, course activity and DST gaps', () {
    final records = PlanningRecords(
      ownerId: 'alice',
      timeZone: 'UTC',
      courses: [
        CourseDocument(
          metadata: meta('course'),
          code: 'CS',
          title: 'Course',
          term: 'Spring',
        ),
      ],
      meetings: [
        for (final (id, course, minute) in [
          ('gap', 'course', 150),
          ('valid', 'course', 210),
          ('orphan', 'missing', 210),
        ])
          MeetingDocument(
            metadata: meta(id),
            courseId: course,
            title: id,
            meetingKind: MeetingKind.lecture,
            weekday: 7,
            startMinute: minute,
            endMinute: minute + 30,
            timeZone: 'America/New_York',
            validFrom: '2026-03-01',
            validUntil: '2026-03-31',
          ),
      ],
      habits: [
        HabitDocument(
          metadata: meta('habit'),
          title: 'habit',
          weekdays: [7],
          reminderMinute: 210,
          timeZone: 'America/New_York',
          startDate: '2026-03-01',
        ),
      ],
    );
    final selection = CalendarSelection(
      DateTime.utc(2026, 3, 8),
      view: CalendarView.day,
    );
    final campus = CalendarCalculator.compute(
      records,
      TaskMode.campus,
      selection,
    );
    expect(campus.days.single.entries.single.id, 'valid');
    expect(
      campus.days.single.entries.single.at!.toUtc(),
      DateTime.utc(2026, 3, 8, 7, 30),
    );
    expect(
      CalendarCalculator.compute(
        records,
        TaskMode.personal,
        selection,
      ).days.single.entries.single.id,
      'habit',
    );
    expect(
      CalendarCalculator.compute(
        records,
        TaskMode.campus,
        CalendarSelection(DateTime.utc(2026, 4, 5), view: CalendarView.day),
      ).isEmpty,
      isTrue,
    );
    final fold = PlanningRecords(
      ownerId: 'alice',
      timeZone: 'America/New_York',
      habits: [
        HabitDocument(
          metadata: meta('fold'),
          title: 'fold',
          weekdays: [7],
          reminderMinute: 90,
          timeZone: 'America/New_York',
          startDate: '2026-01-01',
        ),
      ],
    );
    expect(
      CalendarCalculator.compute(
        fold,
        TaskMode.personal,
        CalendarSelection(DateTime.utc(2026, 11, 1), view: CalendarView.day),
      ).days.single.entries,
      hasLength(1),
    );
  });

  test('linked overrides are consistent even when their shorter interval ends outside the view', () {
    final records = PlanningRecords(
      ownerId: 'alice',
      timeZone: 'UTC',
      tasks: [
        TaskDocument(
          metadata: meta('task'),
          mode: TaskMode.campus,
          title: 'Generated',
          startsAt: DateTime.utc(2026, 12, 2, 22),
          endsAt: DateTime.utc(2026, 12, 3, 2),
        ),
      ],
      calendar: [
        event(
          'explicit',
          DateTime.utc(2026, 12, 2, 22),
          DateTime.utc(2026, 12, 2, 23),
          source: CalendarSource.task,
          sourceId: 'task',
        ),
      ],
    );
    for (final view in CalendarView.values) {
      final page = CalendarCalculator.compute(
        records,
        TaskMode.campus,
        CalendarSelection(DateTime.utc(2026, 12, 3), view: view),
      );
      expect(
        page.days.singleWhere((d) => d.key == '2026-12-03').entries,
        isEmpty,
      );
    }
  });

  test('calendar arithmetic handles leap days, month clamping and supported boundaries', () {
    final january = CalendarSelection(DateTime.utc(2024, 1, 31));
    expect(january.move(1)!.date, DateTime.utc(2024, 2, 29));
    expect(
      CalendarSelection(
        DateTime.utc(2026, 12, 3),
        view: CalendarView.week,
      ).start,
      DateTime.utc(2026, 11, 30),
    );
    expect(
      CalendarSelection(DateTime.utc(1, 1, 1), view: CalendarView.day).move(-1),
      isNull,
    );
    expect(CalendarSelection(DateTime.utc(9999, 12, 31)).move(1), isNull);
    final records = PlanningRecords(
      ownerId: 'alice',
      timeZone: 'UTC',
      tasks: [task('last', date: '9999-12-31')],
    );
    expect(
      CalendarCalculator.compute(
        records,
        TaskMode.campus,
        CalendarSelection(DateTime.utc(9999, 12, 31)),
      ).days.last.entries.single.id,
      'last',
    );
    expect(() => CalendarSelection(DateTime.utc(0)), throwsArgumentError);
    expect(
      () => CalendarCalculator.compute(
        records,
        TaskMode.campus,
        january,
        timeZone: 'Invalid/Zone',
      ),
      throwsFormatException,
    );
  });
}
