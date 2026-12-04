import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/campus/domain/assignment_order.dart';
import 'package:tarteeb/features/campus/presentation/assignment_list_screen.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';

import '../../support/assignment_list.dart';
import '../../support/planning_store.dart';

void main() {
  Future<GoRouter> mount(
    WidgetTester tester,
    ControlledPlanningStore store, {
    String location = '/campus/assignments',
    bool pending = false,
    bool dark = false,
  }) async {
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(
          path: '/campus/assignments',
          builder: (_, state) => Scaffold(
            body: CustomScrollView(
              slivers: [
                AssignmentListScreen(
                  sort: AssignmentSort.parse(state.uri.queryParameters['sort']),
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
                Text('Task ${state.pathParameters['id']}'),
                TextButton(
                  onPressed: () => context.pop(),
                  child: const Text('Return to assignments'),
                ),
              ],
            ),
          ),
        ),
        GoRoute(
          path: '/campus/courses/:id',
          builder: (context, state) => Scaffold(
            body: Column(
              children: [
                Text('Course ${state.pathParameters['id']}'),
                TextButton(
                  onPressed: () => context.pop(),
                  child: const Text('Return to assignments'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          persistentTasksEnabledProvider.overrideWithValue(true),
          planningRepositoriesProvider.overrideWithValue(
            firestorePlanningRepositories(store),
          ),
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

  Finder row(String id) => find.byKey(ValueKey('assignment-row-$id'));
  void order(WidgetTester tester, List<String> ids) {
    for (var i = 1; i < ids.length; i++) {
      expect(
        tester.getTopLeft(row(ids[i - 1])).dy,
        lessThan(tester.getTopLeft(row(ids[i])).dy),
      );
    }
  }

  Future<void> tall(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }

  testWidgets(
    'sort control changes visible order and URL; opening stable task/course links preserves sort on return',
    (tester) async {
      await tall(tester);
      final store = assignmentListStore();
      final router = await mount(tester, store);
      order(tester, ['early', 'middle', 'later', 'undated']);
      expect(find.text('Completed · Normal priority'), findsOneWidget);
      expect(find.text('Generic task'), findsNothing);
      expect(find.text('Personal task'), findsNothing);
      expect(find.text('Archived assignment'), findsNothing);
      await tap(tester, find.byType(DropdownButtonFormField<AssignmentSort>));
      await tap(tester, find.text('Course').last);
      order(tester, ['later', 'undated', 'middle', 'early']);
      expect(
        router.routeInformationProvider.value.uri.queryParameters['sort'],
        'course',
      );
      expect(store.reads.values.reduce((a, b) => a + b), 1);
      expect(
        find.text('CS101 · Computing (Spring) · Archived'),
        findsOneWidget,
      );
      await tap(
        tester,
        find.descendant(of: row('middle'), matching: find.text('Open course')),
      );
      expect(find.text('Course beta'), findsOneWidget);
      await tap(tester, find.text('Return to assignments'));
      order(tester, ['later', 'undated', 'middle', 'early']);
      await tap(
        tester,
        find.descendant(
          of: row('early'),
          matching: find.text('Open assignment'),
        ),
      );
      expect(find.text('Task early'), findsOneWidget);
      store.records.removeWhere(
        (r) => r is TaskDocument && r.metadata.id == 'later',
      );
      await tap(tester, find.text('Return to assignments'));
      expect(row('later'), findsNothing);
      order(tester, ['undated', 'middle', 'early']);
      expect(
        router.routeInformationProvider.value.uri.queryParameters['sort'],
        'course',
      );
    },
  );
  testWidgets('a fresh screen restores course sort directly from its URL', (
    tester,
  ) async {
    await tall(tester);
    await mount(
      tester,
      assignmentListStore(),
      location: AssignmentSort.course.location,
    );
    order(tester, ['later', 'undated', 'middle', 'early']);
    expect(find.text('Course'), findsOneWidget);
  });
  testWidgets(
    'loading and failed reads have explicit feedback and retry; empty is distinct',
    (tester) async {
      final store = assignmentListStore()..readGate = Completer<void>();
      await mount(tester, store, pending: true);
      expect(find.text('Loading assignments'), findsOneWidget);
      expect(find.text('No assignments yet'), findsNothing);
      store.readError = const RepositoryFailure(FailureKind.network);
      store.readGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      store.readError = null;
      store.records.removeWhere((r) => r is TaskDocument);
      await tap(tester, find.text('Retry'));
      expect(find.text('No assignments yet'), findsOneWidget);
    },
  );
  testWidgets(
    'missing course retains the assignment without a misleading course link',
    (tester) async {
      await tall(tester);
      final store = assignmentListStore();
      store.records.removeWhere(
        (r) => r is CourseDocument && r.metadata.id == 'gamma',
      );
      await mount(tester, store);
      expect(find.text('Unavailable course (gamma)'), findsOneWidget);
      expect(
        find.descendant(of: row('early'), matching: find.text('Open course')),
        findsNothing,
      );
      expect(
        find.descendant(
          of: row('early'),
          matching: find.text('Open assignment'),
        ),
        findsOneWidget,
      );
    },
  );
  for (final dark in [false, true]) {
    testWidgets(
      'sort and assignment actions remain reachable at 320px and 3x text, dark=$dark',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        tester.platformDispatcher.textScaleFactorTestValue = 3;
        addTearDown(() {
          tester.platformDispatcher.clearTextScaleFactorTestValue();
        });
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final store = assignmentListStore();
        store.records.removeWhere(
          (r) => r is TaskDocument && r.metadata.id != 'early',
        );
        await mount(tester, store, dark: dark);
        await tap(tester, find.byType(DropdownButtonFormField<AssignmentSort>));
        await tap(tester, find.text('Course').last);
        await tester.scrollUntilVisible(
          find.text('Open assignment'),
          300,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tap(tester, find.text('Open assignment'));
        expect(find.text('Task early'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
