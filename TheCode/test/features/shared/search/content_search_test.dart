import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/search/domain/content_query.dart';
import 'package:tarteeb/features/shared/search/domain/content_search.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/planning_documents.dart';

DocumentMetadata meta(String id) => DocumentMetadata(id: id, ownerId: 'alice');
PlanningRecords snapshot({
  List<TaskDocument> tasks = const [],
  List<CalendarDocument> calendar = const [],
}) => PlanningRecords(
  ownerId: 'alice',
  timeZone: 'Africa/Cairo',
  tasks: tasks,
  calendar: calendar,
);
List<String> ids(PlanningRecords records, ContentQuery query) =>
    ContentSearch.compute([
      records,
    ], query).map((r) => r.document.metadata.id).toList();

void main() {
  test(
    'case-insensitive terms combine with mode, status, priority and dates',
    () {
      final records = snapshot(
        tasks: [
          TaskDocument(
            metadata: meta('match'),
            mode: TaskMode.campus,
            title: 'Prepare schema',
            notes: 'Review indexes',
            tags: const ['project'],
            priority: TaskPriority.high,
            status: TaskStatus.inProgress,
            dueDate: '2026-12-15',
          ),
          TaskDocument(
            metadata: meta('personal'),
            mode: TaskMode.personal,
            title: 'Prepare schema project',
            priority: TaskPriority.high,
            status: TaskStatus.inProgress,
            dueDate: '2026-12-15',
          ),
          TaskDocument(
            metadata: meta('archived'),
            mode: TaskMode.campus,
            title: 'Prepare schema project',
            priority: TaskPriority.high,
            status: TaskStatus.inProgress,
            dueDate: '2026-12-15',
            archived: true,
          ),
          TaskDocument(
            metadata: meta('completed'),
            mode: TaskMode.campus,
            title: 'Prepare schema project',
            priority: TaskPriority.high,
            status: TaskStatus.completed,
            dueDate: '2026-12-15',
          ),
        ],
      );
      expect(
        ids(
          records,
          const ContentQuery(
            text: '  SCHEMA   project ',
            mode: TaskMode.campus,
            status: TaskStatus.inProgress,
            priority: TaskPriority.high,
            from: '2026-12-15',
            until: '2026-12-15',
          ),
        ),
        ['match'],
      );
      expect(ids(records, const ContentQuery(text: 'indexes')), ['match']);
      expect(ids(records, const ContentQuery(text: 'missing')), isEmpty);
      expect(ids(records, const ContentQuery()), hasLength(3));
      expect(
        () => ContentSearch.compute([records], const ContentQuery()).clear(),
        throwsUnsupportedError,
      );
    },
  );

  test(
    'inclusive local dates, date-only deadlines, unscheduled and midnight end',
    () {
      final records = snapshot(
        tasks: [
          TaskDocument(
            metadata: meta('utc'),
            mode: TaskMode.campus,
            title: 'A',
            dueAt: DateTime.utc(2026, 12, 14, 23),
          ),
          TaskDocument(
            metadata: meta('day'),
            mode: TaskMode.campus,
            title: 'B',
            dueDate: '2026-12-15',
          ),
          TaskDocument(
            metadata: meta('undated'),
            mode: TaskMode.campus,
            title: 'C',
          ),
          TaskDocument(
            metadata: meta('scheduled'),
            mode: TaskMode.personal,
            title: 'D',
            startsAt: DateTime.utc(2026, 12, 14, 23),
            endsAt: DateTime.utc(2026, 12, 15, 1),
          ),
        ],
        calendar: [
          CalendarDocument(
            metadata: meta('ends-midnight'),
            mode: TaskMode.campus,
            title: 'E',
            startsAt: DateTime.utc(2026, 12, 14, 20),
            endsAt: DateTime.utc(2026, 12, 14, 22),
            timeZone: 'Africa/Cairo',
          ),
        ],
      );
      const query = ContentQuery(from: '2026-12-15', until: '2026-12-15');
      expect(ids(records, query), ['utc', 'day', 'scheduled']);
      expect(
        ContentSearch.compute(
          [records],
          query,
          timeZone: 'UTC',
        ).map((r) => r.document.metadata.id),
        ['day', 'scheduled'],
      );
      expect(ids(records, const ContentQuery(until: '2026-12-14')), [
        'ends-midnight',
      ]);
    },
  );

  test(
    'all supported content is searchable; recurring dates respect weekdays',
    () {
      final documents = sampleDocuments('alice');
      final records = PlanningRecords(
        ownerId: 'alice',
        timeZone: 'Africa/Cairo',
        tasks: documents.whereType<TaskDocument>().toList(),
        courses: documents.whereType<CourseDocument>().toList(),
        meetings: documents.whereType<MeetingDocument>().toList(),
        habits: documents.whereType<HabitDocument>().toList(),
        focus: documents.whereType<FocusDocument>().toList(),
        calendar: documents.whereType<CalendarDocument>().toList(),
      );
      expect(
        ContentSearch.compute([
          records,
        ], const ContentQuery()).map((r) => r.document.kind).toSet(),
        {
          DocumentKind.task,
          DocumentKind.course,
          DocumentKind.meeting,
          DocumentKind.habit,
          DocumentKind.focus,
          DocumentKind.calendar,
        },
      );
      expect(
        ids(records, const ContentQuery(text: 'swapd402')),
        containsAll(['course-1', 'task-1', 'meeting-1']),
      );
      expect(
        ids(
          records,
          const ContentQuery(from: '2026-11-30', until: '2026-11-30'),
        ),
        containsAll(['meeting-1', 'habit-1']),
      );
      expect(
        ids(
          records,
          const ContentQuery(from: '2026-12-01', until: '2026-12-01'),
        ),
        isNot(contains('meeting-1')),
      );
      expect(
        ids(records, const ContentQuery(from: '2027-01-01')),
        isNot(contains('meeting-1')),
      );
      expect(
        ids(records, const ContentQuery(until: '2026-11-28')),
        isNot(contains('habit-1')),
      );
      expect(
        ContentSearch.compute(
          [records],
          const ContentQuery(priority: TaskPriority.normal),
        ).every((r) => r.document is TaskDocument),
        isTrue,
      );
    },
  );

  test('invalid dates, reversed ranges and long searches are rejected', () {
    for (final query in [
      const ContentQuery(from: '2026-02-30'),
      const ContentQuery(until: '2026-2-01'),
      const ContentQuery(from: '2026-12-16', until: '2026-12-15'),
      ContentQuery(text: 'x' * 201),
    ]) {
      expect(query.error, isNotNull);
      expect(
        () => ContentSearch.compute([snapshot()], query),
        throwsFormatException,
      );
    }
    expect(const ContentQuery(from: '2028-02-29').error, isNull);
  });

  test(
    'URLs round trip filters and restoration keeps only supported parameters',
    () {
      const query = ContentQuery(
        text: 'Read & learn / العربية',
        mode: TaskMode.personal,
        status: TaskStatus.completed,
        priority: TaskPriority.low,
        from: '2026-12-01',
        until: '2026-12-31',
      );
      final location = query.location(TaskMode.campus);
      expect(
        AppRoutes.destination('$location&external=https://example.com'),
        location,
      );
      expect(
        ContentQuery.parse(
          Uri.parse(location).queryParameters,
          TaskMode.campus,
        ),
        query,
      );
      expect(ContentQuery.parse({}, TaskMode.personal).mode, TaskMode.personal);
      expect(ContentQuery.parse({'mode': 'all'}, TaskMode.campus).mode, isNull);
      expect(
        ContentQuery.parse({'status': 'invalid'}, TaskMode.campus).status,
        isNull,
      );
      expect(
        AppRoutes.destination('https://example.com/campus/search'),
        isNull,
      );
    },
  );
}
