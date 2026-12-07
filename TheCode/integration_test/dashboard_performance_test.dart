import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard.dart';
import 'package:tarteeb/features/shared/dashboard/data/cached_dashboard_repository.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard_repository.dart';
import 'package:tarteeb/features/shared/dashboard/presentation/mode_dashboard_screen.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/data/in_memory_task_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../test/support/navigation.dart';

// No production Firebase, user content, credentials, or identifiers in reports.
class BenchmarkDashboard implements DashboardRepository {
  BenchmarkDashboard(this.now) {
    for (final mode in TaskMode.values) {
      records[mode] = DashboardRecords(
        ownerId: ownerId,
        timeZone: 'UTC',
        tasks: [
          for (var i = 0; i < 1000; i++)
            TaskDocument(
              metadata: DocumentMetadata(id: 'task-$i', ownerId: ownerId),
              mode: mode,
              title: 'Benchmark task',
              dueAt: now.add(Duration(minutes: i + 1)),
            ),
        ],
        calendar: [
          for (var i = 0; i < 1000; i++)
            CalendarDocument(
              metadata: DocumentMetadata(id: 'event-$i', ownerId: ownerId),
              mode: mode,
              title: 'Benchmark event',
              timeZone: 'UTC',
              startsAt: now.add(Duration(minutes: i + 1)),
              endsAt: now.add(Duration(minutes: i + 31)),
              sourceType: CalendarSource.task,
              sourceId: 'task-$i',
            ),
        ],
      );
    }
  }
  final DateTime now;
  final records = <TaskMode, DashboardRecords>{};
  int reads = 0;
  Completer<void>? gate;
  @override
  String get ownerId => 'benchmark';
  @override
  Future<DashboardRecords> read(TaskMode mode) async {
    reads++;
    await (gate?.future ??
        Future<void>.delayed(const Duration(milliseconds: 900)));
    return records[mode]!;
  }
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  WidgetController.hitTestWarningShouldBeFatal = true;
  testWidgets('dashboard readiness and gestures with delayed data', (
    tester,
  ) async {
    final now = DateTime.utc(2026, 12, 8, 8);
    final source = BenchmarkDashboard(now);
    const optimized = bool.fromEnvironment(
      'PERF_OPTIMIZED',
      defaultValue: true,
    );
    final cache = CachedDashboardRepository(source);
    addTearDown(cache.dispose);
    final navigation = await readyNavigation();
    final metrics = <String, Object?>{};
    binding.reportData = {'readiness': metrics};
    Future<int> ready() async {
      final clock = Stopwatch()..start();
      while (find.byType(DashboardCountCard).evaluate().isEmpty) {
        if (clock.elapsed > const Duration(seconds: 45)) {
          fail('Dashboard readiness timeout');
        }
        await tester.pump(const Duration(milliseconds: 16));
      }
      await tester.pump();
      return clock.elapsedMilliseconds;
    }

    final cold = Stopwatch()..start();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          liveDashboardEnabledProvider.overrideWithValue(true),
          dashboardRepositoryProvider.overrideWithValue(
            optimized ? cache : source,
          ),
          dashboardClockProvider.overrideWithValue(() => now),
          taskRepositoryProvider.overrideWith(
            (_) => InMemoryTaskRepository([]),
          ),
        ],
        child: TarteebApp(navigation: navigation, initialLocation: '/campus'),
      ),
    );
    await ready();
    metrics['cold_campus_ms'] = cold.elapsedMilliseconds;
    Future<int> select(String label) async {
      final clock = Stopwatch()..start();
      await tester.tap(find.text(label).last);
      await tester.pump();
      await ready();
      await tester.pumpAndSettle();
      return clock.elapsedMilliseconds;
    }

    metrics['cold_personal_ms'] = await select('Personal');
    metrics['warm_campus_ms'] = await select('Campus');
    metrics['warm_personal_ms'] = await select('Personal');
    metrics['repository_reads'] = source.reads;
    if (optimized) {
      expect(metrics['warm_campus_ms'], lessThan(3000));
      expect(metrics['warm_personal_ms'], lessThan(3000));
      expect(source.reads, 2);
    }
    final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
    router.go('/campus/upcoming');
    await tester.pumpAndSettle();
    metrics['built_activity_cards'] = find
        .byType(DashboardActivityCard)
        .evaluate()
        .length;
    if (optimized) expect(metrics['built_activity_cards'], lessThan(30));
    await binding.watchPerformance(() async {
      for (var i = 0; i < 5; i++) {
        await tester.fling(
          find.byType(Scrollable).last,
          const Offset(0, -600),
          1200,
        );
        await tester.pumpAndSettle();
      }
    }, reportKey: 'scroll');
    router.go('/campus');
    await tester.pumpAndSettle();
    source.gate = Completer<void>();
    final beforeRefresh = source.reads;
    await tester.ensureVisible(find.text('Refresh'));
    await tester.tap(find.text('Refresh'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(source.reads, beforeRefresh + 1);
    await tester.ensureVisible(find.text('Campus tasks').last);
    await tester.pump();
    final gesture = Stopwatch()..start();
    await tester.tap(find.text('Campus tasks').last);
    await tester.pumpAndSettle();
    metrics['navigation_while_pending_ms'] = gesture.elapsedMilliseconds;
    expect(router.routeInformationProvider.value.uri.path, '/campus/tasks');
    expect(find.text('Campus tasks'), findsWidgets);
    expect(source.gate!.isCompleted, isFalse);
    source.gate!.complete();
    await tester.pumpAndSettle();
    binding.reportData = {...?binding.reportData, 'readiness': metrics};
  });
}
