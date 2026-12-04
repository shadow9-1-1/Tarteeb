import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/app_routes.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/campus/application/assignment_list_providers.dart';
import 'package:tarteeb/features/campus/domain/assignment_order.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/application/planning_revision.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/assignment_list.dart';

PlanningRecords records({
  List<TaskDocument>? tasks,
  List<CourseDocument>? courses,
}) {
  final all = assignmentListStore().records;
  return PlanningRecords(
    ownerId: 'alice',
    timeZone: 'Africa/Cairo',
    tasks: tasks ?? all.whereType<TaskDocument>().toList(),
    courses: courses ?? all.whereType<CourseDocument>().toList(),
  );
}

List<String> ids(AssignmentList list) =>
    list.entries.map((e) => e.task.metadata.id).toList();
TaskDocument task(
  String id, {
  String course = 'alpha',
  String? date,
  DateTime? at,
}) => TaskDocument(
  metadata: DocumentMetadata(id: id, ownerId: 'alice'),
  mode: TaskMode.campus,
  title: id,
  courseId: course,
  dueDate: date,
  dueAt: at,
);

void main() {
  test('date and course order include all statuses but exclude unlinked, Personal and archived tasks', () {
    final data = records();
    expect(ids(AssignmentOrder.compute(data, AssignmentSort.dueDate)), [
      'early',
      'middle',
      'later',
      'undated',
    ]);
    final list = AssignmentOrder.compute(data, AssignmentSort.course);
    expect(ids(list), ['later', 'undated', 'middle', 'early']);
    expect(list.entries[2].courseLabel, contains('Spring'));
    expect(list.entries[2].courseLabel, contains('Archived'));
    expect(() => list.entries.clear(), throwsUnsupportedError);
    expect(data.tasks.first.metadata.id, 'later');
  });
  test('equal deadlines use distinct course IDs then stable task IDs regardless of input order', () {
    final courses = [
      for (final id in ['b', 'a'])
        CourseDocument(
          metadata: DocumentMetadata(id: id, ownerId: 'alice'),
          code: 'CS101',
          title: 'Same',
          term: 'Fall',
        ),
    ];
    final tasks = [
      task('z', course: 'a', date: '2027-01-01'),
      task('b', course: 'b', date: '2027-01-01'),
      task('a', course: 'a', date: '2027-01-01'),
    ];
    for (final sort in AssignmentSort.values) {
      for (final input in [tasks, tasks.reversed.toList()]) {
        expect(
          ids(
            AssignmentOrder.compute(
              records(tasks: input, courses: courses),
              sort,
            ),
          ),
          ['a', 'z', 'b'],
        );
      }
    }
  });
  test('timed dates honor the account zone, all-day dates stay fixed, undated goes last', () {
    final data = records(
      tasks: [
        task('undated'),
        task('all-day', date: '2027-01-01'),
        task('timed', at: DateTime.utc(2027, 1, 1, 23)),
        task('morning', at: DateTime.utc(2027, 1, 1, 8)),
      ],
    );
    expect(ids(AssignmentOrder.compute(data, AssignmentSort.dueDate)), [
      'morning',
      'all-day',
      'timed',
      'undated',
    ]);
    expect(
      ids(
        AssignmentOrder.compute(data, AssignmentSort.dueDate, timeZone: 'UTC'),
      ),
      ['morning', 'timed', 'all-day', 'undated'],
    );
  });
  test('unavailable courses retain assignments and sort after known courses in course order', () {
    final data = records(
      tasks: [
        task('missing', course: 'gone', date: '2026-01-01'),
        task('known', date: '2027-01-01'),
      ],
    );
    expect(ids(AssignmentOrder.compute(data, AssignmentSort.dueDate)), [
      'missing',
      'known',
    ]);
    final sorted = AssignmentOrder.compute(data, AssignmentSort.course);
    expect(ids(sorted), ['known', 'missing']);
    expect(sorted.entries.last.courseLabel, 'Unavailable course (gone)');
  });
  test(
    'sort URLs preserve valid choices and sanitize unknown query parameters',
    () {
      expect(
        AppRoutes.destination(
          '/campus/assignments?sort=course&from=https://example.com',
        ),
        AssignmentSort.course.location,
      );
      expect(
        AppRoutes.destination('/campus/assignments?sort=bad'),
        AssignmentSort.dueDate.location,
      );
      expect(AppRoutes.destination('/personal/assignments'), isNull);
      expect(
        AppRoutes.destination('https://example.com/campus/assignments'),
        isNull,
      );
      expect(AssignmentSort.parse(null), AssignmentSort.dueDate);
    },
  );
  test('owner-scoped reads resolve archived courses and sorting reuses the same query; revisions reload', () async {
    final store = assignmentListStore();
    final container = ProviderContainer(
      overrides: [
        planningRepositoriesProvider.overrideWithValue(
          firestorePlanningRepositories(store),
        ),
      ],
    );
    addTearDown(container.dispose);
    final dateSub = container.listen(
      assignmentListProvider(AssignmentSort.dueDate),
      (_, _) {},
    );
    final courseSub = container.listen(
      assignmentListProvider(AssignmentSort.course),
      (_, _) {},
    );
    addTearDown(dateSub.close);
    addTearDown(courseSub.close);
    expect(
      ids(
        await container.read(
          assignmentListProvider(AssignmentSort.dueDate).future,
        ),
      ),
      ['early', 'middle', 'later', 'undated'],
    );
    final sorted = await container.read(
      assignmentListProvider(AssignmentSort.course).future,
    );
    expect(sorted.entries[2].course!.archived, isTrue);
    expect(store.reads, {TaskMode.campus: 1});
    store.records.add(task('new', date: '2026-01-01'));
    container
        .read(planningRevisionProvider(TaskMode.campus).notifier)
        .changed();
    expect(
      ids(
        await container.read(
          assignmentListProvider(AssignmentSort.dueDate).future,
        ),
      ).first,
      'new',
    );
    expect(store.reads[TaskMode.campus], 2);
  });
  test('read errors fail the list and explicit retry recovers', () async {
    final store = assignmentListStore()
      ..readError = const RepositoryFailure(FailureKind.network);
    final container = ProviderContainer(
      overrides: [
        planningRepositoriesProvider.overrideWithValue(
          firestorePlanningRepositories(store),
        ),
      ],
    );
    addTearDown(container.dispose);
    final sub = container.listen(
      assignmentListProvider(AssignmentSort.dueDate),
      (_, _) {},
    );
    addTearDown(sub.close);
    await expectLater(
      container.read(assignmentListProvider(AssignmentSort.dueDate).future),
      throwsA(isA<RepositoryFailure>()),
    );
    store.readError = null;
    container.invalidate(assignmentRecordsProvider);
    expect(
      (await container.read(
        assignmentListProvider(AssignmentSort.dueDate).future,
      )).entries,
      hasLength(4),
    );
  });
  test(
    'pending old-owner read cannot populate the replacement account',
    () async {
      final alice = assignmentListStore()..readGate = Completer<void>();
      final bob = assignmentListStore('bob');
      final container = ProviderContainer(
        overrides: [
          planningRepositoriesProvider.overrideWithValue(
            firestorePlanningRepositories(alice),
          ),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen(
        assignmentListProvider(AssignmentSort.course),
        (_, _) {},
      );
      addTearDown(sub.close);
      await Future<void>.delayed(Duration.zero);
      container.updateOverrides([
        planningRepositoriesProvider.overrideWithValue(
          firestorePlanningRepositories(bob),
        ),
      ]);
      final list = await container.read(
        assignmentListProvider(AssignmentSort.course).future,
      );
      expect(
        list.entries.every((e) => e.task.metadata.ownerId == 'bob'),
        isTrue,
      );
      alice.readGate!.complete();
      await Future<void>.delayed(Duration.zero);
      expect(
        (await container.read(
          assignmentListProvider(AssignmentSort.course).future,
        )).entries.every((e) => e.task.metadata.ownerId == 'bob'),
        isTrue,
      );
    },
  );
  test('foreign records from a faulty data source fail closed', () async {
    final store = assignmentListStore();
    store.records.add(
      TaskDocument(
        metadata: DocumentMetadata(id: 'foreign', ownerId: 'bob'),
        mode: TaskMode.campus,
        title: 'Private',
        courseId: 'alpha',
      ),
    );
    final container = ProviderContainer(
      overrides: [
        planningRepositoriesProvider.overrideWithValue(
          firestorePlanningRepositories(store),
        ),
      ],
    );
    addTearDown(container.dispose);
    await expectLater(
      container.read(assignmentRecordsProvider.future),
      throwsA(
        isA<RepositoryFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.forbidden,
        ),
      ),
    );
  });
}
