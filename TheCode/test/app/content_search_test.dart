import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/dashboard/data/planning_dashboard_repository.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/search/application/content_search_view_model.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/presentation/task_detail_screen.dart';

import '../support/navigation.dart';
import '../support/planning_store.dart';

Finder field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

GoRouter router(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!
        as GoRouter;

Future<void> mount(
  WidgetTester tester,
  ControlledPlanningStore store, {
  String location = '/campus/search',
  bool signedIn = true,
}) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
  final navigation = testNavigation(
    auth: TestAuthSession(authenticated: signedIn),
  );
  await navigation.initialize();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        contentSearchRepositoryProvider.overrideWithValue(
          PlanningDashboardRepository(firestorePlanningRepositories(store)),
        ),
        taskRepositoryProvider.overrideWithValue(
          InMemoryTaskRepository(
            store.records
                .whereType<TaskDocument>()
                .map((d) => d.toDomain())
                .toList(),
          ),
        ),
      ],
      child: TarteebApp(
        navigation: navigation,
        initialLocation: location,
        demoAccessEnabled: true,
      ),
    ),
  );
}

void main() {
  testWidgets(
    'combined controls, detail/back, reload, clear and mode isolation',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = ControlledPlanningStore();
      await mount(tester, store);
      await tester.pumpAndSettle();
      expect(find.text('Search and filter'), findsOneWidget);
      await tester.enterText(field('Search content'), 'SCHEMA');
      await tester.enterText(field('From date'), '2026-12-03');
      await tester.enterText(field('Through date'), '2026-12-03');
      await tapVisible(
        tester,
        find.byType(DropdownButtonFormField<TaskPriority>),
      );
      await tapVisible(tester, find.text('High').last);
      await tapVisible(
        tester,
        find.byType(DropdownButtonFormField<TaskStatus>),
      );
      await tapVisible(tester, find.text('To do').last);
      await tapVisible(tester, find.text('Apply filters'));
      expect(find.text('1 result'), findsOneWidget);
      expect(find.text('Prepare schema'), findsOneWidget);
      expect(find.text('Groceries'), findsNothing);
      final location = router(tester).routeInformationProvider.value.uri
          .toString();
      expect(Uri.parse(location).queryParameters, {
        'q': 'SCHEMA',
        'mode': 'campus',
        'status': 'toDo',
        'priority': 'high',
        'from': '2026-12-03',
        'until': '2026-12-03',
      });
      await tapVisible(tester, find.text('Prepare schema'));
      expect(
        tester.widget<TaskDetailScreen>(find.byType(TaskDetailScreen)).taskId,
        'task-1',
      );
      router(tester).pop();
      await tester.pumpAndSettle();
      expect(
        router(tester).routeInformationProvider.value.uri.toString(),
        location,
      );
      await mount(tester, store, location: location);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(field('Search content')).controller!.text,
        'SCHEMA',
      );
      expect(find.text('1 result'), findsOneWidget);
      await tapVisible(tester, find.text('Clear filters'));
      expect(
        tester.widget<TextField>(field('From date')).controller!.text,
        isEmpty,
      );
      await tapVisible(tester, find.byType(DropdownButtonFormField<TaskMode>));
      await tapVisible(
        tester,
        find
            .descendant(
              of: find.byType(DropdownMenuItem<TaskMode>),
              matching: find.text('Personal'),
            )
            .last,
      );
      await tester.enterText(field('Search content'), 'Groceries');
      await tapVisible(tester, find.text('Apply filters'));
      expect(find.widgetWithText(ListTile, 'Groceries'), findsOneWidget);
      expect(find.text('Prepare schema'), findsNothing);
      await tapVisible(tester, find.widgetWithText(ListTile, 'Groceries'));
      expect(
        tester.widget<TaskDetailScreen>(find.byType(TaskDetailScreen)).mode,
        TaskMode.personal,
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'invalid drafts preserve applied query and no matches can be cleared',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await mount(
        tester,
        ControlledPlanningStore(),
        location: '/campus/search?q=schema&priority=high',
      );
      await tester.pumpAndSettle();
      final before = router(tester).routeInformationProvider.value.uri;
      await tester.enterText(field('From date'), '2026-12-10');
      await tester.enterText(field('Through date'), '2026-12-01');
      await tapVisible(tester, find.text('Apply filters'));
      expect(
        find.text('The end date must be on or after the start date.'),
        findsOneWidget,
      );
      expect(router(tester).routeInformationProvider.value.uri, before);
      expect(find.text('Prepare schema'), findsOneWidget);
      await tapVisible(tester, find.text('Clear filters'));
      await tester.enterText(field('Search content'), 'no-such-content');
      await tapVisible(tester, find.text('Apply filters'));
      expect(find.text('No matching content'), findsOneWidget);
      await tapVisible(tester, find.text('Clear filters').first);
      expect(find.text('No matching content'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );

  testWidgets('loading, sanitized error, retry and narrow large-text layout', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1100, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final store = ControlledPlanningStore()..readGate = Completer<void>();
    await mount(tester, store);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Searching your content'), findsOneWidget);
    store.readError = const RepositoryFailure(FailureKind.network);
    store.readGate!.complete();
    await tester.pumpAndSettle();
    expect(find.text('Retry'), findsOneWidget);
    store.readError = null;
    await tapVisible(tester, find.text('Retry'));
    expect(find.text('Retry'), findsNothing);
    tester.view.physicalSize = const Size(360, 900);
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Apply filters'));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  for (final mode in TaskMode.values) {
    testWidgets(
      '${mode.name} deep link is guarded and retains filters after sign-in',
      (tester) async {
        final store = ControlledPlanningStore();
        await mount(
          tester,
          store,
          location: '/${mode.name}/search?q=project&mode=all&priority=high',
          signedIn: false,
        );
        await tester.pumpAndSettle();
        expect(store.reads, isEmpty);
        await tapVisible(tester, find.text('Enter demo workspace'));
        expect(
          router(tester).routeInformationProvider.value.uri.path,
          '/${mode.name}/search',
        );
        expect(
          router(tester)
              .routeInformationProvider
              .value
              .uri
              .queryParameters['q'],
          'project',
        );
        expect(store.reads.keys.toSet(), TaskMode.values.toSet());
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }
}
