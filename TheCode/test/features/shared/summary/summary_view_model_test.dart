import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/planning/application/planning_revision.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/summary/application/summary_view_model.dart';
import 'package:tarteeb/features/shared/summary/data/planning_summary_repository.dart';
import 'package:tarteeb/features/shared/summary/domain/productivity_summary.dart';
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/planning_store.dart';

class PendingSummary implements ProductivitySummaryRepository {
  PendingSummary(this.ownerId);
  @override
  final String ownerId;
  final pending = Completer<SummaryRecords>();
  @override
  Future<SummaryRecords> read(TaskMode mode) => pending.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const range = SummaryRange('2026-12-15', '2026-12-15');
  final provider = summaryViewModelProvider((TaskMode.campus, range));
  test('persisted data is mode scoped, revisions refresh and recreation restores totals', () async {
    final store = ControlledPlanningStore();
    final repository = PlanningSummaryRepository(
      firestorePlanningRepositories(store),
    );
    ProviderContainer mount() => ProviderContainer(
      overrides: [
        productivitySummaryRepositoryProvider.overrideWithValue(repository),
      ],
    );
    final container = mount();
    addTearDown(container.dispose);
    container.listen(provider, (_, _) {});
    expect((await container.read(provider.future)).completedTasks, isEmpty);
    expect(store.reads, {TaskMode.campus: 2});
    await container.read(
      summaryViewModelProvider((
        TaskMode.campus,
        const SummaryRange('2026-12-01', '2026-12-31'),
      )).future,
    );
    expect(store.reads, {TaskMode.campus: 2});
    store.records.add(
      TaskDocument(
        metadata: store.newMetadata(),
        mode: TaskMode.campus,
        title: 'Recorded completion',
        status: TaskStatus.completed,
        completedAt: DateTime.utc(2026, 12, 15),
      ),
    );
    container
        .read(planningRevisionProvider(TaskMode.campus).notifier)
        .changed();
    expect(
      (await container.read(provider.future)).completedTasks,
      hasLength(1),
    );
    final restored = mount();
    addTearDown(restored.dispose);
    expect((await restored.read(provider.future)).completedTasks, hasLength(1));
    expect(
      (await container.read(
        summaryViewModelProvider((TaskMode.personal, range)).future,
      )).completedTasks,
      isEmpty,
    );
  });
  test('late previous-owner response is discarded and wrong-owner results are rejected', () async {
    final alice = PendingSummary('alice'), bob = PendingSummary('bob');
    final container = ProviderContainer(
      overrides: [
        productivitySummaryRepositoryProvider.overrideWithValue(alice),
      ],
    );
    addTearDown(container.dispose);
    container.listen(provider, (_, _) {});
    await container.pump();
    container.updateOverrides([
      productivitySummaryRepositoryProvider.overrideWithValue(bob),
    ]);
    await container.pump();
    bob.pending.complete(
      SummaryRecords(
        ownerId: 'bob',
        mode: TaskMode.campus,
        timeZone: 'UTC',
        tasks: [],
        sessions: [],
      ),
    );
    expect((await container.read(provider.future)).isEmpty, isTrue);
    alice.pending.complete(
      SummaryRecords(
        ownerId: 'alice',
        mode: TaskMode.campus,
        timeZone: 'UTC',
        tasks: [
          Task(
            id: 'private',
            title: 'Private',
            mode: TaskMode.campus,
            status: TaskStatus.completed,
            completedAt: DateTime.utc(2026, 12, 15),
          ),
        ],
        sessions: [],
      ),
    );
    await container.pump();
    expect((await container.read(provider.future)).isEmpty, isTrue);
    final wrong = PendingSummary('bob')
      ..pending.complete(
        SummaryRecords(
          ownerId: 'alice',
          mode: TaskMode.campus,
          timeZone: 'UTC',
          tasks: [],
          sessions: [],
        ),
      );
    container.updateOverrides([
      productivitySummaryRepositoryProvider.overrideWithValue(wrong),
    ]);
    await expectLater(
      container.read(provider.future),
      throwsA(isA<RepositoryFailure>()),
    );
  });
  test(
    'read failures never become zero totals and explicit retry recovers',
    () async {
      final store = ControlledPlanningStore()
        ..readError = const RepositoryFailure(FailureKind.network);
      final container = ProviderContainer(
        overrides: [
          productivitySummaryRepositoryProvider.overrideWithValue(
            PlanningSummaryRepository(firestorePlanningRepositories(store)),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.listen(provider, (_, _) {});
      await expectLater(
        container.read(provider.future),
        throwsA(isA<RepositoryFailure>()),
      );
      store.readError = null;
      container.invalidate(summaryRecordsProvider(TaskMode.campus));
      expect((await container.read(provider.future)).isEmpty, isTrue);
    },
  );
}
