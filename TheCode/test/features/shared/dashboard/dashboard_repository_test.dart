import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/dashboard/data/planning_dashboard_repository.dart';
import 'package:tarteeb/features/shared/dashboard/data/cached_dashboard_repository.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard_repository.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/application/planning_revision.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/planning_store.dart';

class PendingDashboard implements DashboardRepository {
  PendingDashboard(this.ownerId);
  @override
  final String ownerId;
  final completer = Completer<DashboardRecords>();
  @override
  Future<DashboardRecords> read(TaskMode mode) => completer.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('repository queries only the selected mode, using persisted profile and records', () async {
    final store = ControlledPlanningStore();
    final repository = PlanningDashboardRepository(
      firestorePlanningRepositories(store),
    );
    final campus = await repository.read(TaskMode.campus);
    expect(campus.timeZone, 'Africa/Cairo');
    expect(campus.tasks.single.title, 'Prepare schema');
    expect(campus.courses, hasLength(1));
    expect(campus.habits, isEmpty);
    expect(store.reads, {TaskMode.campus: 5});
    final personal = await repository.read(TaskMode.personal);
    expect(personal.tasks.single.title, 'Groceries');
    expect(personal.courses, isEmpty);
    expect(personal.habits, hasLength(1));
    expect(store.reads, {TaskMode.campus: 5, TaskMode.personal: 4});
    expect(() => campus.tasks.clear(), throwsUnsupportedError);
  });
  test('missing profile and unavailable reads fail instead of returning zero totals', () async {
    final store = ControlledPlanningStore();
    final repository = PlanningDashboardRepository(
      firestorePlanningRepositories(store),
    );
    store.records.removeWhere((r) => r.kind == DocumentKind.user);
    await expectLater(
      repository.read(TaskMode.campus),
      throwsA(
        isA<RepositoryFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.notFound,
        ),
      ),
    );
    store.readError = const RepositoryFailure(FailureKind.network);
    await expectLater(
      repository.read(TaskMode.personal),
      throwsA(
        isA<RepositoryFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.network,
        ),
      ),
    );
  });
  test('acknowledged mutation refreshes only its dashboard and survives new provider container', () async {
    final store = ControlledPlanningStore();
    ProviderContainer makeContainer() => ProviderContainer(
      overrides: [
        planningRepositoriesProvider.overrideWithValue(
          firestorePlanningRepositories(store),
        ),
        dashboardRepositoryProvider.overrideWith((ref) {
          final cache = CachedDashboardRepository(
            PlanningDashboardRepository(
              ref.watch(planningRepositoriesProvider),
            ),
            revision: (mode) => ref.read(planningRevisionProvider(mode)),
          );
          ref.onDispose(cache.dispose);
          return cache;
        }),
        dashboardClockProvider.overrideWithValue(
          () => DateTime.utc(2026, 12, 1, 12),
        ),
      ],
    );
    final container = makeContainer();
    addTearDown(container.dispose);
    container.listen(dashboardViewModelProvider(TaskMode.campus), (_, _) {});
    container.listen(dashboardViewModelProvider(TaskMode.personal), (_, _) {});
    expect(
      (await container.read(dashboardViewModelProvider(TaskMode.campus).future))
          .openTasks,
      1,
    );
    expect(
      (await container.read(
        dashboardViewModelProvider(TaskMode.personal).future,
      )).openTasks,
      1,
    );
    final personalReads = store.reads[TaskMode.personal];
    store.writeGate = Completer<void>();
    container.listen(planningTasks.mutations(TaskMode.campus), (_, _) {});
    final pending = container
        .read(planningTasks.mutations(TaskMode.campus).notifier)
        .create(
          TaskDocument(
            metadata: store.newMetadata(),
            mode: TaskMode.campus,
            title: 'Saved work',
          ),
        );
    expect(
      (await container.read(dashboardViewModelProvider(TaskMode.campus).future))
          .openTasks,
      1,
    );
    store.writeGate!.complete();
    await pending;
    expect(
      (await container.read(dashboardViewModelProvider(TaskMode.campus).future))
          .openTasks,
      2,
    );
    expect(store.reads[TaskMode.personal], personalReads);
    final relaunched = makeContainer();
    addTearDown(relaunched.dispose);
    expect(
      (await relaunched.read(
        dashboardViewModelProvider(TaskMode.campus).future,
      )).openTasks,
      2,
    );
  });
  test('old owner response cannot populate the new owner dashboard', () async {
    final alice = PendingDashboard('alice'), bob = PendingDashboard('bob');
    final container = ProviderContainer(
      overrides: [dashboardRepositoryProvider.overrideWithValue(alice)],
    );
    addTearDown(container.dispose);
    container.listen(dashboardViewModelProvider(TaskMode.campus), (_, _) {});
    await container.pump();
    container.updateOverrides([
      dashboardRepositoryProvider.overrideWithValue(bob),
    ]);
    await container.pump();
    bob.completer.complete(DashboardRecords(ownerId: 'bob', timeZone: 'UTC'));
    expect(
      (await container.read(dashboardViewModelProvider(TaskMode.campus).future))
          .openTasks,
      0,
    );
    alice.completer.complete(
      DashboardRecords(
        ownerId: 'alice',
        timeZone: 'UTC',
        tasks: [
          TaskDocument(
            metadata: DocumentMetadata(id: 'secret', ownerId: 'alice'),
            mode: TaskMode.campus,
            title: 'Private',
          ),
        ],
      ),
    );
    await container.pump();
    expect(
      (await container.read(dashboardViewModelProvider(TaskMode.campus).future))
          .openTasks,
      0,
    );
  });
  test('clock tick recalculates dates without rereading storage', () async {
    final store = ControlledPlanningStore();
    final ticks = StreamController<DateTime>();
    addTearDown(ticks.close);
    final container = ProviderContainer(
      overrides: [
        dashboardRepositoryProvider.overrideWithValue(
          PlanningDashboardRepository(firestorePlanningRepositories(store)),
        ),
        dashboardClockProvider.overrideWithValue(
          () => DateTime.utc(2026, 12, 1, 20),
        ),
        dashboardNowProvider.overrideWith((ref) => ticks.stream),
      ],
    );
    addTearDown(container.dispose);
    container.listen(dashboardViewModelProvider(TaskMode.personal), (_, _) {});
    expect(
      (await container.read(
        dashboardViewModelProvider(TaskMode.personal).future,
      )).dueToday,
      1,
    );
    final reads = store.reads[TaskMode.personal];
    ticks.add(DateTime.utc(2026, 12, 1, 22));
    await container.pump();
    final updated = await container.read(
      dashboardViewModelProvider(TaskMode.personal).future,
    );
    expect(updated.dueToday, 0);
    expect(updated.overdueTasks, 1);
    expect(store.reads[TaskMode.personal], reads);
  });
}
