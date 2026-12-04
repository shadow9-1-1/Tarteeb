import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/campus/application/course_detail_providers.dart';
import 'package:tarteeb/features/campus/domain/course_detail.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/application/planning_revision.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/course_details.dart';
import '../../support/planning_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('all linked assignments include completed, overdue, future and undated; IDs isolate identical codes', () {
    final detail = CourseDetailCalculator.compute(
      courseDetailsFixture(),
      'course-a',
      courseNow,
    )!;
    expect(detail.assignments.map((t) => t.title), [
      'completed',
      'overdue',
      'today',
      'future',
      'unscheduled',
    ]);
    expect(detail.isOverdue(detail.assignments[0]), isFalse);
    expect(detail.isOverdue(detail.assignments[1]), isTrue);
    expect(detail.isOverdue(detail.assignments[2]), isFalse);
    expect(() => detail.assignments.clear(), throwsUnsupportedError);
    expect(
      CourseDetailCalculator.compute(
        courseDetailsFixture(),
        'missing',
        courseNow,
      ),
      isNull,
    );
  });
  test('upcoming events resolve direct and indirect IDs, deduplicate overrides and include ongoing events', () {
    final detail = CourseDetailCalculator.compute(
      courseDetailsFixture(),
      'course-a',
      courseNow,
    )!;
    expect(detail.events.map((e) => e.title), [
      'today',
      'lecture-override',
      'assignment-event',
      'course-event',
    ]);
    expect(detail.events.where((e) => e.sourceId == 'lecture'), hasLength(1));
    expect(() => detail.events.clear(), throwsUnsupportedError);
    final later = CourseDetailCalculator.compute(
      courseDetailsFixture(),
      'course-a',
      courseNow.add(const Duration(hours: 4)),
    )!;
    expect(
      later.events.map((e) => e.title),
      isNot(contains('lecture-override')),
    );
  });
  test('archived course retains assignments and hides upcoming events', () {
    final detail = CourseDetailCalculator.compute(
      courseDetailsFixture(archived: true),
      'course-a',
      courseNow,
    )!;
    expect(detail.course.archived, isTrue);
    expect(detail.assignments, hasLength(5));
    expect(detail.events, isEmpty);
  });
  test('date-only overdue follows account calendar day and completed stays completed', () {
    final now = DateTime.utc(2026, 12, 4, 23);
    final cairo = CourseDetailCalculator.compute(
      courseDetailsFixture(),
      'course-a',
      now,
    )!;
    final utc = CourseDetailCalculator.compute(
      courseDetailsFixture(),
      'course-a',
      now,
      timeZone: 'UTC',
    )!;
    expect(
      cairo.isOverdue(cairo.assignments.singleWhere((t) => t.title == 'today')),
      isTrue,
    );
    expect(
      utc.isOverdue(utc.assignments.singleWhere((t) => t.title == 'today')),
      isFalse,
    );
  });

  ProviderContainer make(ControlledPlanningStore store) {
    final container = ProviderContainer(
      overrides: [
        planningRepositoriesProvider.overrideWithValue(
          firestorePlanningRepositories(store),
        ),
        appClockProvider.overrideWithValue(() => courseNow),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test(
    'reads only Campus collections and missing course makes no related queries',
    () async {
      final store = ControlledPlanningStore();
      final container = make(store);
      expect(
        await container.read(courseDetailRecordsProvider('missing').future),
        isNull,
      );
      expect(store.reads, isEmpty);
      final detail = await container.read(
        courseDetailProvider('course-1').future,
      );
      expect(detail!.assignments.single.title, 'Prepare schema');
      expect(store.reads, {TaskMode.campus: 3});
      expect(store.writes, 0);
    },
  );
  test(
    'acknowledged Campus changes refresh; Personal changes do not',
    () async {
      final store = ControlledPlanningStore();
      final container = make(store);
      container.listen(courseDetailProvider('course-1'), (_, _) {});
      await container.read(courseDetailProvider('course-1').future);
      container
          .read(planningRevisionProvider(TaskMode.personal).notifier)
          .changed();
      await container.pump();
      expect(store.reads[TaskMode.campus], 3);
      store.records.add(
        TaskDocument(
          metadata: DocumentMetadata(id: 'added', ownerId: 'alice'),
          mode: TaskMode.campus,
          title: 'Added assignment',
          courseId: 'course-1',
        ),
      );
      container
          .read(planningRevisionProvider(TaskMode.campus).notifier)
          .changed();
      expect(
        (await container.read(courseDetailProvider('course-1').future))!
            .assignments,
        hasLength(2),
      );
    },
  );
  test(
    'unavailable records propagate a safe failure, never an empty detail',
    () async {
      final store = ControlledPlanningStore()
        ..readError = const RepositoryFailure(FailureKind.network);
      final container = make(store);
      await expectLater(
        container.read(courseDetailProvider('course-1').future),
        throwsA(isA<RepositoryFailure>()),
      );
    },
  );
  test(
    'pending old owner result cannot populate a replacement account',
    () async {
      final alice = ControlledPlanningStore()..readGate = Completer<void>();
      final bob = ControlledPlanningStore('bob');
      final container = make(alice);
      container.listen(courseDetailProvider('course-1'), (_, _) {});
      await container.pump();
      container.updateOverrides([
        planningRepositoriesProvider.overrideWithValue(
          firestorePlanningRepositories(bob),
        ),
        appClockProvider.overrideWithValue(() => courseNow),
      ]);
      final detail = await container.read(
        courseDetailProvider('course-1').future,
      );
      expect(detail!.course.metadata.ownerId, 'bob');
      alice.readGate!.complete();
      await container.pump();
      expect(
        container
            .read(courseDetailProvider('course-1'))
            .asData!
            .value!
            .course
            .metadata
            .ownerId,
        'bob',
      );
    },
  );
}
