import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/campus/presentation/course_detail_screen.dart';
import 'package:tarteeb/features/campus/presentation/exam_dialog.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';

import '../../support/course_details.dart';
import '../../support/planning_store.dart';

void main() {
  late ControlledPlanningStore store;
  setUp(() {
    store = ControlledPlanningStore();
  });

  Future<ProviderContainer> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          planningRepositoriesProvider.overrideWithValue(
            firestorePlanningRepositories(store),
          ),
          appClockProvider.overrideWithValue(() => courseNow),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [CourseDetailScreen(courseId: 'course-1')],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.byType(CourseDetailScreen)),
      listen: false,
    );
  }

  Future<void> tap(WidgetTester tester, String label) async {
    final finder = find.text(label).last;
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> enter(WidgetTester tester, String field, String value) async {
    final finder = find.byKey(ValueKey('exam-$field'));
    await tester.ensureVisible(finder);
    await tester.enterText(finder, value);
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester) async {
    await tap(tester, 'Add exam');
    await enter(tester, 'date', '2027-01-12');
    await enter(tester, 'time', '09:15');
    await enter(tester, 'duration', '90');
    await enter(tester, 'location', 'Hall B');
  }

  testWidgets(
    'a failed conflict check leaves the draft intact and retry checks again',
    (tester) async {
      await mount(tester);
      await fill(tester);
      store.readError = const RepositoryFailure(FailureKind.network);
      await tap(tester, 'Save exam');
      expect(store.writes, 0);
      expect(find.text('Could not check your schedule'), findsOneWidget);
      await tap(tester, 'Keep editing');
      expect(find.text('Hall B'), findsOneWidget);
      store.readError = null;
      await tap(tester, 'Save exam');
      expect(store.writes, 1);
      expect(find.text('90 min · Hall B'), findsOneWidget);
    },
  );

  testWidgets('an exam checks a freshly scheduled study plan before writing', (
    tester,
  ) async {
    await mount(tester);
    await fill(tester);
    store.records.add(
      CalendarDocument.studySession(
        metadata: DocumentMetadata(id: 'plan', ownerId: 'alice'),
        course: store.records.whereType<CourseDocument>().single,
        startsAt: DateTime.utc(2027, 1, 12, 8),
        timeZone: 'UTC',
        durationMinutes: 25,
      ),
    );
    await tap(tester, 'Save exam');
    expect(find.text('Schedule conflict'), findsOneWidget);
    expect(find.text('2027-01-12 10:00–10:25 · Africa/Cairo'), findsOneWidget);
    await tap(tester, 'Adjust time');
    expect(store.writes, 0);
    expect(find.text('Hall B'), findsOneWidget);
    await enter(tester, 'duration', '45');
    await tap(tester, 'Save exam');
    expect(find.text('45 min · Hall B'), findsOneWidget);
    expect(store.writes, 1);
  });

  testWidgets(
    'active course links the exam and retains it beyond the upcoming window on reload',
    (tester) async {
      await mount(tester);
      expect(find.text('No exams for this course yet.'), findsOneWidget);
      await fill(tester);
      expect(find.text('2026 Fall · Africa/Cairo'), findsOneWidget);
      await tap(tester, 'Save exam');
      expect(find.byType(ExamDialog), findsNothing);
      final exam = store.records.whereType<CalendarDocument>().singleWhere(
        (e) => e.isExam,
      );
      expect(exam.sourceId, 'course-1');
      expect(exam.metadata.ownerId, 'alice');
      expect(find.text('90 min · Hall B'), findsOneWidget);
      await tap(tester, 'Refresh');
      expect(find.text('2027-01-12 09:15 · Africa/Cairo'), findsOneWidget);
      expect(store.writes, 1);
    },
  );

  testWidgets(
    'invalid fields block submission, rejected writes keep input and pending saves are locked',
    (tester) async {
      await mount(tester);
      await fill(tester);
      await enter(tester, 'duration', '0');
      await enter(tester, 'location', '  ');
      await tap(tester, 'Save exam');
      expect(
        find.text('Enter a positive whole number of minutes.'),
        findsOneWidget,
      );
      expect(find.text('Enter the exam location.'), findsOneWidget);
      expect(store.writes, 0);
      await enter(tester, 'duration', '60');
      await enter(tester, 'location', 'Library');
      store.writeError = const RepositoryFailure(FailureKind.network);
      await tap(tester, 'Save exam');
      expect(find.textContaining('Your changes are not saved'), findsOneWidget);
      expect(find.text('Library'), findsOneWidget);
      store.writeError = null;
      store.writeGate = Completer<void>();
      await tap(tester, 'Save exam');
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Please wait…'),
            )
            .onPressed,
        isNull,
      );
      store.writeGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('60 min · Library'), findsOneWidget);
      expect(store.writes, 2);
    },
  );

  testWidgets('uncertain creation checks the same ID before allowing a retry', (
    tester,
  ) async {
    await mount(tester);
    await fill(tester);
    store.writeError = const RepositoryFailure(
      FailureKind.timeout,
      writeMayHaveCommitted: true,
    );
    await tap(tester, 'Save exam');
    expect(find.text('Save exam'), findsNothing);
    store.records.add(
      CalendarDocument.exam(
        metadata: store.newMetadata(),
        course: store.records.whereType<CourseDocument>().single,
        startsAt: DateTime.utc(2027, 1, 12, 7, 15),
        timeZone: 'Africa/Cairo',
        durationMinutes: 90,
        location: 'Hall B',
      ),
    );
    await tap(tester, 'Check saved exam');
    expect(find.byType(ExamDialog), findsNothing);
    expect(find.text('90 min · Hall B'), findsOneWidget);
    expect(store.writes, 1);
  });

  testWidgets('missing or archived courses do not expose exam creation', (
    tester,
  ) async {
    final course = store.records.whereType<CourseDocument>().single;
    store.records.remove(course);
    await mount(tester);
    expect(find.text('Course not found'), findsOneWidget);
    expect(find.text('Add exam'), findsNothing);
    store.records.add(
      PlanningDocument.fromFields(course.metadata, course.kind, {
        ...course.fields,
        'archived': true,
      }),
    );
    await tap(tester, 'Refresh');
    expect(find.textContaining('This course is archived'), findsOneWidget);
    expect(find.text('Add exam'), findsNothing);
  });

  testWidgets('switching accounts hides the previous draft', (tester) async {
    final container = await mount(tester);
    await fill(tester);
    final other = ControlledPlanningStore('bob');
    container.updateOverrides([
      planningRepositoriesProvider.overrideWithValue(
        firestorePlanningRepositories(other),
      ),
      appClockProvider.overrideWithValue(() => courseNow),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Course unavailable'), findsOneWidget);
    expect(find.text('Hall B'), findsNothing);
    expect(store.writes + other.writes, 0);
  });

  testWidgets('large text on a narrow phone supports validation and cancel', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await mount(tester);
    await tap(tester, 'Add exam');
    await tap(tester, 'Save exam');
    expect(tester.takeException(), isNull);
    await tap(tester, 'Cancel');
    expect(store.writes, 0);
  });
}
