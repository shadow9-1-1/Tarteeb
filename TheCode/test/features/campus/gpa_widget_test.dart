import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/campus/presentation/gpa_screen.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/navigation.dart';
import '../../support/planning_store.dart';

void main() {
  late ControlledPlanningStore store;
  setUp(() => store = ControlledPlanningStore());
  Future<void> mount(WidgetTester tester, {bool live = true}) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          planningRepositoriesProvider.overrideWithValue(
            firestorePlanningRepositories(store),
          ),
          liveDashboardEnabledProvider.overrideWithValue(live),
        ],
        child: const MaterialApp(
          home: Scaffold(body: CustomScrollView(slivers: [GpaScreen()])),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder key(String name) => find.byKey(ValueKey(name));
  Future<void> edit(WidgetTester tester, String name, String value) async {
    await tester.ensureVisible(key(name));
    await tester.enterText(key(name), value);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'grade validates credits, retries a failed write and survives reload',
    (tester) async {
      await mount(tester);
      expect(find.text('GPA estimate'), findsOneWidget);
      expect(find.text('No grade yet · Excluded'), findsOneWidget);
      expect(store.reads, {TaskMode.campus: 1});
      await tapVisible(tester, key('edit-grade-course-1'));
      await edit(tester, 'gpa-credits', '31');
      await tapVisible(tester, find.text('A · 4'));
      await tapVisible(tester, find.text('Save grade'));
      expect(find.textContaining('Enter credits between'), findsOneWidget);
      expect(store.writes, 0);
      await edit(tester, 'gpa-credits', '3');
      store.writeError = const RepositoryFailure(FailureKind.network);
      await tapVisible(tester, find.text('Save grade'));
      expect(store.records.whereType<CourseDocument>().single.grade, isNull);
      store.writeError = null;
      await tapVisible(tester, find.text('Save grade'));
      expect(find.text('4.00 / 4'), findsOneWidget);
      await mount(tester);
      expect(find.text('4.00 / 4'), findsOneWidget);
      await tapVisible(tester, key('edit-grade-course-1'));
      await edit(tester, 'gpa-credits', '0');
      await tapVisible(tester, find.text('Save grade'));
      expect(find.text('Zero credits · Excluded'), findsOneWidget);
      expect(find.textContaining('to see an estimate'), findsOneWidget);
      await tapVisible(tester, key('edit-grade-course-1'));
      await tapVisible(tester, find.text('Ungraded'));
      await tapVisible(tester, find.text('Save grade'));
      expect(store.records.whereType<CourseDocument>().single.grade, isNull);
    },
  );

  testWidgets(
    'scale rejects duplicates, keeps removed grades and can restore defaults',
    (tester) async {
      store.records
        ..removeWhere((e) => e is CourseDocument)
        ..add(
          CourseDocument(
            metadata: DocumentMetadata(id: 'alpha', ownerId: 'alice'),
            code: 'CS',
            title: 'Development',
            term: 'Fall',
            grade: 'A',
            credits: 3,
          ),
        );
      await mount(tester);
      await tapVisible(tester, find.text('Configure grading scale'));
      await edit(tester, 'gpa-label-0', 'a+');
      await tapVisible(tester, find.text('Save scale'));
      expect(find.text('Grade A+ appears twice.'), findsOneWidget);
      expect(store.writes, 0);
      await edit(tester, 'gpa-label-0', 'hd');
      await edit(tester, 'gpa-points-0', '5');
      await tapVisible(tester, find.text('Save scale'));
      await mount(tester);
      expect(
        store.records.whereType<UserDocument>().single.gradingScale!['HD'],
        5,
      );
      expect(
        find.text('Grade A is outside your scale · Excluded'),
        findsOneWidget,
      );
      await tapVisible(tester, find.text('Configure grading scale'));
      await tapVisible(tester, find.text('Restore 4.0 scale'));
      await tapVisible(tester, find.text('Save scale'));
      expect(find.text('4.00 / 4'), findsOneWidget);
    },
  );
  testWidgets(
    'conflicting scale change reloads without overwriting saved data',
    (tester) async {
      await mount(tester);
      await tapVisible(tester, find.text('Configure grading scale'));
      await edit(tester, 'gpa-points-0', '5');
      store.writeError = const RepositoryFailure(FailureKind.conflict);
      await tapVisible(tester, find.text('Save scale'));
      expect(find.text('Save scale'), findsNothing);
      expect(store.writes, 1);
      await tapVisible(tester, find.text('Reload saved data'));
      expect(
        store.records.whereType<UserDocument>().single.gradingScale,
        isNull,
      );
      expect(store.writes, 1);
      expect(store.reads[TaskMode.campus], 2);
    },
  );

  testWidgets(
    'offline read retries, empty and signed-out states avoid stale grades',
    (tester) async {
      store.readError = const RepositoryFailure(FailureKind.network);
      await mount(tester);
      store.readError = null;
      store.records.removeWhere((e) => e is CourseDocument);
      await tapVisible(tester, find.text('Retry'));
      expect(find.text('No active courses'), findsOneWidget);
      store.reads.clear();
      await mount(tester, live: false);
      expect(find.textContaining('Sign in'), findsOneWidget);
      expect(store.reads, isEmpty);
    },
  );

  testWidgets(
    'scale rows can be added, removed and cancelled on a narrow screen',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await mount(tester);
      await tapVisible(tester, find.text('Configure grading scale'));
      await tapVisible(tester, find.text('Add grade'));
      await edit(tester, 'gpa-label-13', 'HD');
      await tapVisible(tester, find.byTooltip('Remove grade 14'));
      expect(key('gpa-label-13'), findsNothing);
      await tapVisible(tester, find.text('Cancel'));
      expect(store.writes, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
