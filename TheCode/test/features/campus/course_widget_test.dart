import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/campus/presentation/course_management.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';

import '../../support/planning_store.dart';

Future<ProviderContainer> mount(
  WidgetTester tester,
  ControlledPlanningStore store, {
  String? id,
}) async {
  final container = ProviderContainer(
    overrides: [
      planningRepositoriesProvider.overrideWithValue(
        firestorePlanningRepositories(store),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(body: CourseManagement(courseId: id)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

Future<void> tap(WidgetTester tester, String label) async {
  final finder = find.text(label).last;
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> enter(WidgetTester tester, String field, String text) async {
  final finder = find.byKey(ValueKey('course-$field'));
  await tester.ensureVisible(finder);
  await tester.enterText(finder, text);
}

Future<void> fill(WidgetTester tester) async {
  for (final (field, value) in [
    ('code', 'CS101'),
    ('title', 'Computing'),
    ('term', 'Fall 2026'),
    ('instructor', 'Dr. Ali'),
    ('color', '#123ABC'),
    ('credits', '3.5'),
  ]) {
    await enter(tester, field, value);
  }
}

void main() {
  testWidgets(
    'validates, keeps draft after rejection and waits for one acknowledged create',
    (tester) async {
      final store = ControlledPlanningStore();
      await mount(tester, store);
      await tap(tester, 'Add course');
      await tap(tester, 'Save course');
      expect(find.text('Enter the course code.'), findsOneWidget);
      expect(store.writes, 0);
      await fill(tester);
      store.writeError = const RepositoryFailure(FailureKind.network);
      await tap(tester, 'Save course');
      expect(find.textContaining('Your changes are not saved'), findsOneWidget);
      expect(find.text('Computing'), findsOneWidget);
      store.writeError = null;
      store.writeGate = Completer<void>();
      await tester.tap(find.text('Save course'));
      await tester.pump();
      expect(find.text('Saving…'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Saving…'))
            .onPressed,
        isNull,
      );
      expect(find.byType(CourseDialog), findsOneWidget);
      expect(store.writes, 2);
      store.writeGate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(CourseDialog), findsNothing);
      final saved = store.records.whereType<CourseDocument>().last;
      expect(saved.metadata.id, 'new-record');
      expect(saved.credits, 3.5);
      expect(saved.color, '#123ABC');
    },
  );

  testWidgets('edits keep identity and grade and can clear optional credits', (
    tester,
  ) async {
    final store = ControlledPlanningStore();
    final original = store.records.whereType<CourseDocument>().single;
    store.records
      ..remove(original)
      ..add(
        PlanningDocument.fromFields(original.metadata, original.kind, {
          ...original.fields,
          'grade': 'A-',
        }),
      );
    await mount(tester, store, id: original.metadata.id);
    await tap(tester, 'Edit course');
    await enter(tester, 'code', 'CHANGED');
    await enter(tester, 'instructor', 'Dr. Ali');
    await enter(tester, 'credits', '');
    await tap(tester, 'Save course');
    final saved = store.records.whereType<CourseDocument>().single;
    expect(saved.metadata, same(original.metadata));
    expect(saved.code, 'CHANGED');
    expect(saved.grade, 'A-');
    expect(saved.credits, isNull);
    expect(
      store.records.whereType<TaskDocument>().first.courseId,
      original.metadata.id,
    );
  });

  testWidgets(
    'archive prompts about links, cancel is safe, confirmation retains linked records',
    (tester) async {
      final store = ControlledPlanningStore();
      await mount(tester, store, id: 'course-1');
      await tap(tester, 'Archive course');
      expect(
        find.textContaining('1 assignments/tasks, 1 meetings'),
        findsOneWidget,
      );
      expect(find.textContaining('Nothing is deleted'), findsOneWidget);
      await tap(tester, 'Cancel');
      expect(store.writes, 0);
      await tap(tester, 'Archive course');
      await tap(tester, 'Archive');
      expect(store.records.whereType<CourseDocument>().single.archived, isTrue);
      expect(store.records.whereType<TaskDocument>().first.archived, isFalse);
      expect(
        store.records.whereType<MeetingDocument>().single.courseId,
        'course-1',
      );
      expect(find.text('Edit course'), findsNothing);
      expect(find.textContaining('Course archived'), findsOneWidget);
    },
  );

  testWidgets('archive cannot proceed while links fail; retry recovers', (
    tester,
  ) async {
    final store = ControlledPlanningStore();
    await mount(tester, store, id: 'course-1');
    store.readError = const RepositoryFailure(FailureKind.network);
    await tap(tester, 'Archive course');
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Archive'))
          .onPressed,
      isNull,
    );
    expect(store.writes, 0);
    store.readError = null;
    await tap(tester, 'Retry');
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Archive'))
          .onPressed,
      isNotNull,
    );
  });

  testWidgets(
    'uncertain create reconciles by the same ID without a duplicate write',
    (tester) async {
      final store = ControlledPlanningStore();
      await mount(tester, store);
      await tap(tester, 'Add course');
      await fill(tester);
      store.writeError = const RepositoryFailure(
        FailureKind.network,
        writeMayHaveCommitted: true,
      );
      await tap(tester, 'Save course');
      expect(find.text('Check saved course'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Save course'),
            )
            .onPressed,
        isNull,
      );
      store.records.add(
        CourseDocument(
          metadata: store.newMetadata(),
          code: 'CS101',
          title: 'Computing',
          term: 'Fall 2026',
          instructor: 'Dr. Ali',
          color: '#123ABC',
          credits: 3.5,
        ),
      );
      await tap(tester, 'Check saved course');
      expect(find.byType(CourseDialog), findsNothing);
      expect(store.writes, 1);
    },
  );

  testWidgets('account replacement hides old draft and blocks saving it', (
    tester,
  ) async {
    final store = ControlledPlanningStore();
    final container = await mount(tester, store);
    await tap(tester, 'Add course');
    await fill(tester);
    container.updateOverrides([
      planningRepositoriesProvider.overrideWithValue(
        firestorePlanningRepositories(ControlledPlanningStore('bob')),
      ),
    ]);
    await tester.pumpAndSettle();
    expect(find.textContaining('Your account changed'), findsOneWidget);
    expect(find.text('Computing'), findsNothing);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Save course'),
          )
          .onPressed,
      isNull,
    );
    expect(store.writes, 0);
  });

  testWidgets('form fits a small screen at large text scale', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await mount(tester, ControlledPlanningStore());
    await tap(tester, 'Add course');
    await fill(tester);
    expect(tester.takeException(), isNull);
    await tap(tester, 'Cancel');
    expect(find.byType(CourseDialog), findsNothing);
  });
}
