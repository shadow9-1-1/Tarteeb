import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/dashboard/data/planning_dashboard_repository.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_records.dart';
import 'package:tarteeb/features/shared/search/application/content_search_view_model.dart';
import 'package:tarteeb/features/shared/search/domain/content_query.dart';
import 'package:tarteeb/features/shared/search/domain/content_search_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';

import '../../../support/planning_store.dart';

class PendingSearch implements ContentSearchRepository {
  PendingSearch(this.ownerId);
  @override
  final String ownerId;
  final pending = Completer<PlanningRecords>();
  @override
  Future<PlanningRecords> read(TaskMode mode) => pending.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'persistent content, acknowledged changes and a new container agree',
    () async {
      final store = ControlledPlanningStore();
      ProviderContainer mount() => ProviderContainer(
        overrides: [
          planningRepositoriesProvider.overrideWithValue(
            firestorePlanningRepositories(store),
          ),
          contentSearchRepositoryProvider.overrideWith(
            (ref) => PlanningDashboardRepository(
              ref.watch(planningRepositoriesProvider),
            ),
          ),
        ],
      );
      final container = mount();
      addTearDown(container.dispose);
      const query = ContentQuery(
        text: 'schema',
        mode: TaskMode.campus,
        priority: TaskPriority.high,
      );
      final provider = contentSearchViewModelProvider(query);
      container.listen(provider, (_, _) {});
      expect(await container.read(provider.future), hasLength(1));
      expect(store.reads, {TaskMode.campus: 5});
      await container.read(
        contentSearchViewModelProvider(
          const ContentQuery(text: 'fictional', mode: TaskMode.campus),
        ).future,
      );
      expect(
        store.reads,
        {TaskMode.campus: 5},
        reason: 'Filtering is deterministic, without rereading on each query.',
      );
      container.listen(planningTasks.mutations(TaskMode.campus), (_, _) {});
      await container
          .read(planningTasks.mutations(TaskMode.campus).notifier)
          .create(
            TaskDocument(
              metadata: store.newMetadata(),
              mode: TaskMode.campus,
              title: 'New schema',
              priority: TaskPriority.high,
            ),
          );
      expect(await container.read(provider.future), hasLength(2));
      final restored = mount();
      addTearDown(restored.dispose);
      expect(await restored.read(provider.future), hasLength(2));
      expect(
        (await container.read(
          contentSearchViewModelProvider(
            const ContentQuery(text: 'groceries', mode: TaskMode.personal),
          ).future,
        )).every((result) => result.mode == TaskMode.personal),
        isTrue,
      );
    },
  );

  test(
    'owner replacement discards a late response and rejects wrong ownership',
    () async {
      final alice = PendingSearch('alice'), bob = PendingSearch('bob');
      const query = ContentQuery(mode: TaskMode.campus);
      final provider = contentSearchViewModelProvider(query);
      final container = ProviderContainer(
        overrides: [contentSearchRepositoryProvider.overrideWithValue(alice)],
      );
      addTearDown(container.dispose);
      container.listen(provider, (_, _) {});
      await container.pump();
      container.updateOverrides([
        contentSearchRepositoryProvider.overrideWithValue(bob),
      ]);
      await container.pump();
      bob.pending.complete(PlanningRecords(ownerId: 'bob', timeZone: 'UTC'));
      expect(await container.read(provider.future), isEmpty);
      alice.pending.complete(
        PlanningRecords(
          ownerId: 'alice',
          timeZone: 'UTC',
          tasks: [
            TaskDocument(
              metadata: DocumentMetadata(id: 'private', ownerId: 'alice'),
              mode: TaskMode.campus,
              title: 'Private content',
            ),
          ],
        ),
      );
      await container.pump();
      expect(await container.read(provider.future), isEmpty);
      final wrong = PendingSearch('bob')
        ..pending.complete(PlanningRecords(ownerId: 'alice', timeZone: 'UTC'));
      container.updateOverrides([
        contentSearchRepositoryProvider.overrideWithValue(wrong),
      ]);
      await expectLater(
        container.read(provider.future),
        throwsA(isA<RepositoryFailure>()),
      );
    },
  );

  test(
    'a failed mode fails the entire all-mode search; explicit retry recovers',
    () async {
      final store = ControlledPlanningStore()
        ..readError = const RepositoryFailure(FailureKind.network);
      final container = ProviderContainer(
        overrides: [
          contentSearchRepositoryProvider.overrideWithValue(
            PlanningDashboardRepository(firestorePlanningRepositories(store)),
          ),
        ],
      );
      addTearDown(container.dispose);
      final provider = contentSearchViewModelProvider(const ContentQuery());
      container.listen(provider, (_, _) {});
      await expectLater(
        container.read(provider.future),
        throwsA(isA<RepositoryFailure>()),
      );
      store.readError = null;
      for (final mode in TaskMode.values) {
        container.invalidate(searchRecordsProvider(mode));
      }
      final results = await container.read(provider.future);
      expect(results.map((r) => r.mode).toSet(), TaskMode.values.toSet());
    },
  );
}
