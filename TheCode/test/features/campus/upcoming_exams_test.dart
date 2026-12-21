import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/features/campus/application/upcoming_exam_providers.dart';
import 'package:tarteeb/features/campus/domain/upcoming_exams.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/application/planning_revision.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/planning_store.dart';
import '../../support/upcoming_exams.dart';

void main() {
  final data = examFixture('alice');
  final courses = data.whereType<CourseDocument>().toList();
  final events = data.whereType<CalendarDocument>().toList();
  final next = events.singleWhere((event) => event.metadata.id == 'next');
  PlanningRecords records(
    List<CalendarDocument> calendar, {
    List<CourseDocument>? active,
  }) => PlanningRecords(
    ownerId: 'alice',
    timeZone: 'Africa/Cairo',
    courses: active ?? courses,
    calendar: calendar,
  );
  CalendarDocument copy(String id, Map<String, Object?> patch) =>
      PlanningDocument.fromFields(
        DocumentMetadata(id: id, ownerId: 'alice'),
        next.kind,
        {...next.fields, ...patch},
      ) as CalendarDocument;

  test('all upcoming exams sorted by start and stable ID, including beyond seven days', () {
    final list = UpcomingExams.compute(
      records([
        ...events,
        copy('a', {'sourceId': 'systems'}),
        copy('missing', {'sourceId': 'none'}),
        copy('hidden', {'archived': true}),
        CalendarDocument(
          metadata: DocumentMetadata(id: 'personal', ownerId: 'alice'),
          mode: TaskMode.personal,
          title: 'Exam',
          startsAt: next.startsAt,
          endsAt: next.endsAt,
          timeZone: 'UTC',
        ),
      ]),
      examNow,
    );
    expect(list.entries.map((e) => e.exam.metadata.id), ['a', 'next', 'later']);
    expect(list.entries.map((e) => e.course.metadata.id), [
      'systems',
      'app',
      'systems',
    ]);
    expect(list.entries.last.label, 'Starts in 10 days 2 hr');
    expect(list.entries.first.label, 'Starts in 1 hr 15 min');
    expect(list.entries.first.localStart.hour, 13);
    expect(() => list.entries.clear(), throwsUnsupportedError);
    final archived = PlanningDocument.fromFields(
      courses.first.metadata,
      DocumentKind.course,
      {...courses.first.fields, 'archived': true},
    ) as CourseDocument;
    expect(
      UpcomingExams.compute(
        records([next], active: [archived]),
        examNow,
      ).entries,
      isEmpty,
    );
  });

  test(
    'countdown changes at the final second, exact start and exclusive end',
    () {
      UpcomingExams at(DateTime now) =>
          UpcomingExams.compute(records([next]), now);
      final before = at(
        next.startsAt.subtract(const Duration(milliseconds: 200)),
      );
      expect(before.entries.single.label, 'Starts in 1 sec');
      expect(before.nextChange, const Duration(milliseconds: 200));
      expect(
        at(next.startsAt).entries.single.label,
        'In progress · 1 hr 30 min left',
      );
      expect(
        at(next.endsAt.subtract(const Duration(seconds: 1)))
            .entries
            .single
            .label,
        'In progress · 1 sec left',
      );
      expect(at(next.endsAt).entries, isEmpty);
      expect(at(next.endsAt).nextChange, isNull);
      final partial = at(
        next.startsAt.subtract(const Duration(minutes: 1, seconds: 15)),
      );
      expect(partial.entries.single.label, 'Starts in 2 min');
      expect(partial.nextChange, const Duration(seconds: 15));
    },
  );

  test('a DST clock jump changes local time, never elapsed time', () {
    final now = DateTime.utc(2027, 3, 14, 6, 30);
    final exam = copy('dst', {
      'startsAt': now.add(const Duration(hours: 1)),
      'endsAt': now.add(const Duration(minutes: 150)),
    });
    final east = UpcomingExams.compute(
      records([exam]),
      now,
      timeZone: 'America/New_York',
    ).entries.single;
    final west = UpcomingExams.compute(
      records([exam]),
      now,
      timeZone: 'America/Los_Angeles',
    ).entries.single;
    expect(east.localStart.hour, 3);
    expect(west.localStart.day, 13);
    expect(east.label, 'Starts in 1 hr');
    expect(west.label, east.label);
  });

  test(
    'the server query excludes generic events and only Campus revisions reload',
    () async {
      final store = ControlledPlanningStore()..records.clear();
      store.records.addAll(data);
      final repositories = firestorePlanningRepositories(store);
      final container = ProviderContainer(
        overrides: [
          liveDashboardEnabledProvider.overrideWithValue(true),
          planningRepositoriesProvider.overrideWithValue(repositories),
        ],
      );
      addTearDown(container.dispose);
      container.listen(examRecordsProvider, (_, _) {});
      expect(
        (await container.read(examRecordsProvider.future)).calendar
            .map((e) => e.metadata.id),
        unorderedEquals(['later', 'next', 'ended']),
      );
      expect(store.reads, {TaskMode.campus: 2});
      container
          .read(planningRevisionProvider(TaskMode.personal).notifier)
          .changed();
      await container.pump();
      expect(store.reads[TaskMode.campus], 2);
      store.records.remove(next);
      container
          .read(planningRevisionProvider(TaskMode.campus).notifier)
          .changed();
      expect(
        (await container.read(examRecordsProvider.future)).calendar,
        hasLength(2),
      );
      expect(store.reads[TaskMode.campus], 4);
      expect(store.writes, 0);
    },
  );

  test('only the Campus exam route is restorable', () {
    expect(AppRoutes.destination('/campus/exams?owner=other'), '/campus/exams');
    expect(AppRoutes.destination('/personal/exams'), isNull);
  });
}
