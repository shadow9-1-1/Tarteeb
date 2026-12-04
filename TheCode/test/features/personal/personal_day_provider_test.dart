import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/personal/application/personal_day_provider.dart';
import 'package:tarteeb/features/shared/dashboard/application/dashboard_view_model.dart';
import 'package:tarteeb/features/shared/dashboard/data/planning_dashboard_repository.dart';
import 'package:tarteeb/features/shared/dashboard/domain/dashboard.dart';
import 'package:tarteeb/features/shared/planning/application/planning_revision.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/settings/application/account_settings_view_model.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../support/planning_store.dart';
import '../shared/dashboard/dashboard_repository_test.dart'
    show PendingDashboard;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('owner records survive provider recreation and changes invalidate the daily projection', () async {
    final store = ControlledPlanningStore();
    ProviderContainer create() {
      final container = ProviderContainer(
        overrides: [
          dashboardRepositoryProvider.overrideWithValue(
            PlanningDashboardRepository(firestorePlanningRepositories(store)),
          ),
          dashboardClockProvider.overrideWithValue(
            () => DateTime.utc(2026, 12, 1, 12),
          ),
        ],
      );
      container.listen(personalDayProvider, (_, _) {});
      return container;
    }

    final first = create();
    final initial = await first.read(personalDayProvider.future);
    expect(initial.tasks.single.title, 'Groceries');
    expect(store.reads.keys, [TaskMode.personal]);
    store.records.add(
      CalendarDocument(
        metadata: DocumentMetadata(id: 'daily-event', ownerId: 'alice'),
        mode: TaskMode.personal,
        title: 'Saved event',
        startsAt: DateTime.utc(2026, 12, 1, 8),
        endsAt: DateTime.utc(2026, 12, 1, 9),
        timeZone: 'UTC',
      ),
    );
    first.read(planningRevisionProvider(TaskMode.personal).notifier).changed();
    final changed = await first.read(personalDayProvider.future);
    expect(changed.events.single.title, 'Saved event');
    first.dispose();
    final second = create();
    addTearDown(second.dispose);
    final restored = await second.read(personalDayProvider.future);
    expect(restored.events.single.title, 'Saved event');
    expect(restored.tasks.single.title, 'Groceries');
    expect(
      store.writes,
      0,
    ); // Reading a daily dashboard never creates daily logs.
  });

  test(
    'profile timezone changes recompute without fetching records again',
    () async {
      final store = ControlledPlanningStore();
      final settings = StreamController<AccountSettingsState>();
      final container = ProviderContainer(
        overrides: [
          dashboardRepositoryProvider.overrideWithValue(
            PlanningDashboardRepository(firestorePlanningRepositories(store)),
          ),
          dashboardClockProvider.overrideWithValue(
            () => DateTime.utc(2026, 12, 1, 23),
          ),
          accountSettingsStateProvider.overrideWith((ref) => settings.stream),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(settings.close);
      container.listen(personalDayProvider, (_, _) {});
      expect(
        (await container.read(personalDayProvider.future)).date,
        '2026-12-02',
      );
      final reads = store.reads[TaskMode.personal];
      settings.add(
        const AccountSettingsState(
          AccountSettingsStatus.ready,
          settings: AppSettings(timeZone: 'UTC'),
        ),
      );
      await container.pump();
      final day = await container.read(personalDayProvider.future);
      expect(day.date, '2026-12-01');
      expect(day.tasks.single.title, 'Groceries');
      expect(store.reads[TaskMode.personal], reads);
    },
  );

  test('late previous-owner read cannot replace the new account and mismatched owner fails', () async {
    final alice = PendingDashboard('alice');
    final bob = PendingDashboard('bob');
    final container = ProviderContainer(
      overrides: [
        dashboardRepositoryProvider.overrideWithValue(alice),
        dashboardClockProvider.overrideWithValue(
          () => DateTime.utc(2026, 12, 1),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(personalDayProvider, (_, _) {});
    await container.pump();
    container.updateOverrides([
      dashboardRepositoryProvider.overrideWithValue(bob),
      dashboardClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 1)),
    ]);
    await container.pump();
    bob.completer.complete(DashboardRecords(ownerId: 'bob', timeZone: 'UTC'));
    expect((await container.read(personalDayProvider.future)).tasks, isEmpty);
    alice.completer.complete(
      DashboardRecords(
        ownerId: 'alice',
        timeZone: 'UTC',
        tasks: [
          TaskDocument(
            metadata: DocumentMetadata(id: 'private', ownerId: 'alice'),
            mode: TaskMode.personal,
            title: 'Alice private',
            dueDate: '2026-12-01',
          ),
        ],
      ),
    );
    await container.pump();
    expect((await container.read(personalDayProvider.future)).tasks, isEmpty);
    final mismatch = PendingDashboard('bob');
    container.updateOverrides([
      dashboardRepositoryProvider.overrideWithValue(mismatch),
      dashboardClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 1)),
    ]);
    mismatch.completer.complete(
      DashboardRecords(ownerId: 'alice', timeZone: 'UTC'),
    );
    await expectLater(
      container.read(personalDayProvider.future),
      throwsA(
        isA<RepositoryFailure>().having(
          (failure) => failure.kind,
          'kind',
          FailureKind.forbidden,
        ),
      ),
    );
  });
}
