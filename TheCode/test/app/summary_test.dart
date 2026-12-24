import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/app_clock.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/summary/application/summary_view_model.dart';
import 'package:tarteeb/features/shared/summary/data/planning_summary_repository.dart';
import 'package:tarteeb/features/shared/summary/presentation/summary_screen.dart';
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
String metric(WidgetTester tester, String label) => tester
    .widgetList<SummaryMetric>(find.byType(SummaryMetric))
    .singleWhere((metric) => metric.label == label)
    .value;

ControlledPlanningStore fixture() {
  final store = ControlledPlanningStore();
  store.records.add(
    TaskDocument(
      metadata: DocumentMetadata(id: 'done', ownerId: 'alice'),
      mode: TaskMode.campus,
      title: 'Finished report',
      status: TaskStatus.completed,
      completedAt: DateTime.utc(2026, 12, 15, 12),
    ),
  );
  store.records.add(
    FocusDocument(
      metadata: DocumentMetadata(id: 'recorded', ownerId: 'alice'),
      mode: TaskMode.campus,
      startedAt: DateTime.utc(2026, 12, 15, 10),
      endedAt: DateTime.utc(2026, 12, 15, 11),
      durationSeconds: 89,
    ),
  );
  return store;
}

Future<void> mount(
  WidgetTester tester,
  ControlledPlanningStore store, {
  String location = '/campus/summary?from=2026-12-15&until=2026-12-15',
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
        productivitySummaryRepositoryProvider.overrideWithValue(
          PlanningSummaryRepository(firestorePlanningRepositories(store)),
        ),
        taskRepositoryProvider.overrideWithValue(
          InMemoryTaskRepository(
            store.records.whereType<TaskDocument>().map(
              (doc) => doc.toDomain(),
            ),
          ),
        ),
        appClockProvider.overrideWithValue(
          () => DateTime.utc(2026, 12, 17, 12),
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
    'range controls, totals, invalid draft, details/back and reload',
    (tester) async {
      tester.view.physicalSize = const Size(1100, 1300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = fixture();
      await mount(tester, store);
      await tester.pumpAndSettle();
      expect(metric(tester, 'Completed tasks'), '1');
      expect(metric(tester, 'Recorded focus time'), '0h 1m 29s');
      await tester.enterText(field('From date'), '2026-12-16');
      await tapVisible(tester, find.text('Show summary'));
      expect(
        find.text('The end date must be on or after the start date.'),
        findsOneWidget,
      );
      expect(metric(tester, 'Completed tasks'), '1');
      await tester.enterText(field('From date'), '2026-12-01');
      await tapVisible(tester, find.text('Show summary'));
      final saved = router(tester).routeInformationProvider.value.uri
          .toString();
      await tapVisible(tester, find.text('Finished report'));
      expect(
        tester.widget<TaskDetailScreen>(find.byType(TaskDetailScreen)).taskId,
        'done',
      );
      router(tester).pop();
      await tester.pumpAndSettle();
      expect(
        router(tester).routeInformationProvider.value.uri.toString(),
        saved,
      );
      await mount(tester, store, location: saved);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(field('From date')).controller!.text,
        '2026-12-01',
      );
      expect(metric(tester, 'Completed tasks'), '1');
      await tapVisible(tester, find.text('Last 7 days'));
      expect(
        tester.widget<TextField>(field('From date')).controller!.text,
        '2026-12-11',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'loading, error/retry, zero totals and narrow large-text layout',
    (tester) async {
      tester.view.physicalSize = const Size(400, 1000);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final store = fixture()..readGate = Completer<void>();
      await mount(
        tester,
        store,
        location: '/personal/summary?from=2026-12-15&until=2026-12-15',
      );
      await tester.pump(const Duration(milliseconds: 200));
      await tester.ensureVisible(find.text('Refresh summary'));
      await tester.pump();
      expect(find.text('Loading your summary'), findsOneWidget);
      store.readError = const RepositoryFailure(FailureKind.network);
      store.readGate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsOneWidget);
      expect(find.byType(SummaryMetric), findsNothing);
      store.readError = null;
      await tapVisible(tester, find.text('Retry'));
      expect(metric(tester, 'Completed tasks'), '0');
      expect(metric(tester, 'Recorded focus time'), '0h 0m 0s');
      await tester.scrollUntilVisible(
        find.text('No activity in this range'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Finished report'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
  );
  for (final mode in TaskMode.values) {
    testWidgets(
      '${mode.name} summary deep link is guarded and restored after sign-in',
      (tester) async {
        final store = fixture();
        await mount(
          tester,
          store,
          location: '/${mode.name}/summary?from=2026-12-15&until=2026-12-15',
          signedIn: false,
        );
        await tester.pumpAndSettle();
        expect(store.reads, isEmpty);
        await tapVisible(tester, find.text('Enter demo workspace'));
        expect(find.byType(SummaryScreen), findsOneWidget);
        expect(
          router(tester)
              .routeInformationProvider
              .value
              .uri
              .queryParameters['from'],
          '2026-12-15',
        );
        expect(store.reads.keys, [mode]);
        await openTool(
          tester,
          mode == TaskMode.campus ? 'Study summary' : 'Summary',
        );
        expect(
          tester.widget<SummaryScreen>(find.byType(SummaryScreen)).mode,
          mode,
        );
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      },
    );
  }
}
