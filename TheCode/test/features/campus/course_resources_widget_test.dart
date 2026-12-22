import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/campus/presentation/course_resources_screen.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/campus/application/course_resource_providers.dart';

import '../../support/navigation.dart';
import '../../support/planning_store.dart';

void main() {
  late ControlledPlanningStore store;
  late List<Uri> opened;
  setUp(() {
    store = ControlledPlanningStore();
    opened = [];
  });
  Future<void> mount(
    WidgetTester tester, {
    String? id = 'course-1',
    bool live = true,
  }) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          planningRepositoriesProvider.overrideWithValue(
            firestorePlanningRepositories(store),
          ),
          liveDashboardEnabledProvider.overrideWithValue(live),
          openResourceLinkProvider.overrideWithValue((uri) async {
            opened.add(uri);
            return false;
          }),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: CustomScrollView(
              slivers: [CourseResourcesScreen(courseId: id)],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder field(String name) => find.byKey(ValueKey('resource-$name'));
  Future<void> tap(WidgetTester tester, String text) =>
      tapVisible(tester, find.text(text));
  Future<void> enter(WidgetTester tester, String name, String value) async {
    await tester.ensureVisible(field(name));
    await tester.enterText(field(name), value);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'empty and invalid input stay in the form, network retry saves one resource and reloads',
    (tester) async {
      store.records.removeWhere((e) => e is CourseResourceDocument);
      await mount(tester);
      expect(find.text('No resources yet'), findsOneWidget);
      await tap(tester, 'Add resource');
      await tap(tester, 'Save resource');
      expect(find.textContaining('Enter a URL'), findsOneWidget);
      await enter(tester, 'url', 'javascript:alert(1)');
      await tap(tester, 'Save resource');
      expect(find.textContaining('Enter a valid'), findsOneWidget);
      expect(store.writes, 0);
      await enter(tester, 'url', ' https://example.org/a#ref ');
      await enter(tester, 'notes', ' Read this.\nDue Monday. ');
      store.writeError = const RepositoryFailure(FailureKind.network);
      await tap(tester, 'Save resource');
      expect(find.textContaining('Your changes are not saved'), findsOneWidget);
      store.writeError = null;
      await tap(tester, 'Save resource');
      final saved = store.records.whereType<CourseResourceDocument>().single;
      expect(saved.courseId, 'course-1');
      expect(saved.notes, 'Read this.\nDue Monday.');
      expect(find.text('Open link'), findsOneWidget);
      await mount(tester);
      expect(find.text(saved.notes), findsOneWidget);
      expect(opened, isEmpty);
      await tap(tester, 'Open link');
      expect(opened.single.toString(), 'https://example.org/a#ref');
      expect(find.textContaining('Could not open'), findsOneWidget);
    },
  );

  testWidgets(
    'edits preserve IDs, clearing URL keeps a note, archive requires confirmation',
    (tester) async {
      await mount(tester);
      await tap(tester, 'Edit');
      await enter(tester, 'url', '');
      await enter(tester, 'notes', 'Week 4');
      await tap(tester, 'Save resource');
      expect(find.text('Week 4'), findsOneWidget);
      expect(find.text('Open link'), findsNothing);
      final edited = store.records.whereType<CourseResourceDocument>().single;
      expect(edited.metadata.id, 'resource-1');
      expect(edited.url, isNull);
      await tapVisible(tester, find.byTooltip('Archive resource'));
      await tap(tester, 'Cancel');
      expect(store.writes, 1);
      await tapVisible(tester, find.byTooltip('Archive resource'));
      await tap(tester, 'Archive');
      expect(
        store.records.whereType<CourseResourceDocument>().single.archived,
        isTrue,
      );
      expect(find.text('No resources yet'), findsOneWidget);
    },
  );

  testWidgets(
    'read error, stale write and unavailable course have recovery paths',
    (tester) async {
      store.readError = const RepositoryFailure(FailureKind.network);
      await mount(tester);
      store.readError = null;
      await tap(tester, 'Retry');
      await tap(tester, 'Edit');
      store.writeError = const RepositoryFailure(FailureKind.conflict);
      await tap(tester, 'Save resource');
      expect(find.text('Save resource'), findsNothing);
      await tap(tester, 'Reload saved data');
      expect(find.text('Read chapter 2'), findsOneWidget);
      await mount(tester, id: 'missing');
      expect(find.text('Course unavailable'), findsOneWidget);
      expect(find.text('Add resource'), findsNothing);
      store.records.removeWhere((e) => e is CourseDocument);
      await mount(tester, id: null);
      expect(find.text('No active courses'), findsOneWidget);
      store.reads.clear();
      await mount(tester, live: false);
      expect(find.textContaining('Sign in'), findsOneWidget);
      expect(store.reads, isEmpty);
    },
  );

  testWidgets('changing accounts closes access to the previous draft', (
    tester,
  ) async {
    await mount(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(CourseResourcesScreen)),
      listen: false,
    );
    await tap(tester, 'Add resource');
    await enter(tester, 'notes', 'Private draft');
    final second = ControlledPlanningStore('bob');
    container.updateOverrides([
      planningRepositoriesProvider.overrideWithValue(
        firestorePlanningRepositories(second),
      ),
      liveDashboardEnabledProvider.overrideWithValue(true),
      openResourceLinkProvider.overrideWithValue((uri) async => false),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Private draft'), findsNothing);
    expect(find.text('Save resource'), findsNothing);
    expect(find.textContaining('Reopen Resources'), findsOneWidget);
    expect(store.writes, 0);
    expect(second.writes, 0);
  });

  testWidgets(
    'long links and form controls fit a narrow screen at double text size',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await mount(tester, id: null);
      await tester.scrollUntilVisible(
        find.text('2026 Fall'),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('2026 Fall'), findsOneWidget);
      await mount(tester);
      await tap(tester, 'Add resource');
      await enter(tester, 'url', 'https://example.org/${'a' * 180}');
      await tap(tester, 'Save resource');
      expect(store.records.whereType<CourseResourceDocument>(), hasLength(2));
      expect(tester.takeException(), isNull);
    },
  );
}
