import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/campus/presentation/campus_screen.dart';
import 'package:tarteeb/features/campus/presentation/course_detail_screen.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';

import '../../support/course_details.dart';
import '../../support/planning_store.dart';

ControlledPlanningStore fixtureStore() {
  final data = courseDetailsFixture();
  final store = ControlledPlanningStore();
  store.records
    ..clear()
    ..addAll([
      UserDocument(
        metadata: DocumentMetadata(id: 'alice', ownerId: 'alice'),
        displayName: 'Alice',
        timeZone: data.timeZone,
      ),
      ...data.courses,
      ...data.tasks,
      ...data.meetings,
      ...data.calendar,
    ]);
  return store;
}

void main() {
  Future<GoRouter> mount(
    WidgetTester tester,
    ControlledPlanningStore store, {
    bool pending = false,
    String id = 'course-a',
    bool dark = false,
  }) async {
    final router = GoRouter(
      initialLocation: '/campus/courses/$id',
      routes: [
        GoRoute(
          path: '/campus/courses/:id',
          builder: (_, state) => Scaffold(
            body: CustomScrollView(
              slivers: [
                CampusScreen(
                  section: 'course',
                  courseId: state.pathParameters['id'],
                ),
              ],
            ),
          ),
        ),
        GoRoute(
          path: '/campus/tasks/:id',
          builder: (context, state) => Scaffold(
            body: Column(
              children: [
                Text('Assignment ${state.pathParameters['id']}'),
                TextButton(
                  onPressed: () => context.pop(),
                  child: const Text('Back to course'),
                ),
              ],
            ),
          ),
        ),
        GoRoute(
          path: '/campus/courses',
          builder: (_, _) => const Scaffold(body: Text('Campus course list')),
        ),
        GoRoute(
          path: '/campus',
          builder: (_, _) => const Scaffold(body: Text('Campus home')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          liveDashboardEnabledProvider.overrideWithValue(true),
          planningRepositoriesProvider.overrideWithValue(
            firestorePlanningRepositories(store),
          ),
          appClockProvider.overrideWithValue(() => courseNow),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          theme: ThemeData(
            brightness: dark ? Brightness.dark : Brightness.light,
          ),
        ),
      ),
    );
    if (pending) {
      await tester.pump();
    } else {
      await tester.pumpAndSettle();
    }
    return router;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'dedicated Campus page shows all assignments and only linked upcoming events',
    (tester) async {
      await mount(tester, fixtureStore());
      expect(find.byType(CourseDetailScreen), findsOneWidget);
      expect(find.text('CS101 · Computing'), findsOneWidget);
      expect(find.text('Assignments'), findsOneWidget);
      expect(find.text('Upcoming events'), findsOneWidget);
      for (final title in [
        'completed',
        'overdue',
        'future',
        'unscheduled',
        'lecture-override',
        'course-event',
        'assignment-event',
      ]) {
        expect(find.text(title), findsOneWidget);
      }
      for (final title in [
        'other',
        'personal',
        'standalone',
        'archived-task',
        'other-event',
        'unlinked-event',
        'expired-event',
        'later-event',
      ]) {
        expect(find.text(title), findsNothing);
      }
      expect(find.text('Completed · Normal priority'), findsOneWidget);
      expect(find.text('To do · Normal priority · Overdue'), findsOneWidget);
      expect(find.text('Due 2026-12-04 · All day'), findsOneWidget);
      expect(find.text('Ongoing'), findsOneWidget);
      expect(find.text('No due date'), findsOneWidget);
    },
  );

  testWidgets(
    'assignment opens with stable ID and return reloads changed records',
    (tester) async {
      final store = fixtureStore();
      await mount(tester, store);
      await tap(
        tester,
        find.byKey(const ValueKey('course-assignment-unscheduled')),
      );
      expect(find.text('Assignment unscheduled'), findsOneWidget);
      final original = store.records.whereType<TaskDocument>().singleWhere(
        (t) => t.metadata.id == 'unscheduled',
      );
      store.records
        ..remove(original)
        ..add(
          PlanningDocument.fromFields(original.metadata, original.kind, {
            ...original.fields,
            'title': 'Updated assignment',
            'status': 'completed',
          }),
        );
      await tap(tester, find.text('Back to course'));
      expect(find.text('Updated assignment'), findsOneWidget);
      expect(find.text('unscheduled'), findsNothing);
      await tap(tester, find.text('Courses'));
      expect(find.text('Campus course list'), findsOneWidget);
    },
  );

  testWidgets(
    'loading, sanitized error and retry do not masquerade as empty lists',
    (tester) async {
      final store = fixtureStore()..readGate = Completer<void>();
      await mount(tester, store, pending: true);
      expect(find.text('Loading course details'), findsOneWidget);
      expect(find.text('No linked assignments'), findsNothing);
      store.readError = const RepositoryFailure(FailureKind.network);
      store.readGate!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('Cannot reach the service'), findsOneWidget);
      expect(find.text('Assignments'), findsNothing);
      store.readError = null;
      await tap(tester, find.text('Retry'));
      expect(find.text('CS101 · Computing'), findsOneWidget);
    },
  );

  testWidgets('empty, archived and missing courses have distinct states', (
    tester,
  ) async {
    final store = fixtureStore();
    store.records.removeWhere(
      (r) => r is TaskDocument || r is MeetingDocument || r is CalendarDocument,
    );
    final router = await mount(tester, store);
    expect(find.text('No linked assignments'), findsOneWidget);
    expect(find.text('No upcoming events'), findsOneWidget);
    final course = store.records.whereType<CourseDocument>().first;
    store.records
      ..remove(course)
      ..add(
        PlanningDocument.fromFields(course.metadata, course.kind, {
          ...course.fields,
          'archived': true,
        }),
      );
    await tap(tester, find.text('Refresh'));
    expect(find.textContaining('This course is archived.'), findsOneWidget);
    expect(find.text('No upcoming events'), findsNothing);
    expect(find.text('Edit course'), findsNothing);
    expect(find.text('Weekly meetings'), findsNothing);
    expect(find.text('Add meeting'), findsNothing);
    router.go('/campus/courses/missing');
    await tester.pumpAndSettle();
    expect(find.text('Course not found'), findsOneWidget);
    expect(find.text('Assignments'), findsNothing);
  });

  testWidgets('course edit remains available and updates the detail header', (
    tester,
  ) async {
    await mount(tester, fixtureStore());
    await tap(tester, find.text('Edit course'));
    final title = find.byKey(const ValueKey('course-title'));
    await tester.ensureVisible(title);
    await tester.enterText(title, 'Renamed course');
    await tap(tester, find.text('Save course'));
    expect(find.text('CS101 · Renamed course'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('course detail fits 320px at 3x text, dark=$dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 3;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await mount(tester, fixtureStore(), dark: dark);
      await tester.ensureVisible(find.text('course-event'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
