import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/firebase/repository_error_mapping.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/firestore_planning_repository.dart';
import 'package:tarteeb/features/shared/planning/data/planning_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/planning_store.dart';

void main() {
  TaskDocument draft(ControlledPlanningStore store) => TaskDocument(
    metadata: store.newMetadata(),
    mode: TaskMode.campus,
    title: 'Await acknowledgment',
  );
  ProviderContainer containerFor(ControlledPlanningStore store) {
    final container = ProviderContainer(
      overrides: [
        planningRepositoriesProvider.overrideWithValue(
          firestorePlanningRepositories(store),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  for (final codec in DocumentCodecs.all) {
    test(
      '${codec.kind.name}: repository reads and acknowledged writes',
      () async {
        final store = ControlledPlanningStore();
        final original = store.records.firstWhere((r) => r.kind == codec.kind);
        if (codec.kind == DocumentKind.user) {
          final repository = FirestoreProfileRepository(store);
          expect((await repository.fetch())!.metadata.ownerId, 'alice');
          expect(repository.newMetadata().id, 'alice');
          expect(
            (await repository.update(original as UserDocument)).documentId,
            'alice',
          );
        } else {
          final repository = FirestoreModeRepository(store, codec);
          expect(
            await repository.fetch(original.metadata.id, original.mode!),
            original,
          );
          expect(await repository.fetch('absent', original.mode!), isNull);
          final opposite = original.mode == TaskMode.campus
              ? TaskMode.personal
              : TaskMode.campus;
          expect(
            await repository.fetch(original.metadata.id, opposite),
            isNull,
          );
          final list = await repository.list(original.mode!);
          expect(list, contains(original));
          expect(() => list.clear(), throwsUnsupportedError);
          expect(
            (await repository.update(original)).documentId,
            original.metadata.id,
          );
        }
      },
    );
  }

  test('SDK failures are classified without leaking backend details', () {
    final cases = {
      'unavailable': FailureKind.network,
      'deadline-exceeded': FailureKind.timeout,
      'unauthenticated': FailureKind.unauthenticated,
      'permission-denied': FailureKind.forbidden,
      'not-found': FailureKind.notFound,
      'already-exists': FailureKind.conflict,
      'invalid-argument': FailureKind.invalidData,
      'internal': FailureKind.unknown,
    };
    for (final entry in cases.entries) {
      final error = FirebaseException(
        plugin: 'cloud_firestore',
        code: entry.key,
        message: 'PRIVATE backend/path/token',
      );
      final failure = mapRepositoryError(error, writing: true);
      expect(failure.kind, entry.value);
      expect(failure.toString(), isNot(contains('PRIVATE')));
      expect(
        failure.writeMayHaveCommitted,
        {
          FailureKind.network,
          FailureKind.timeout,
          FailureKind.unknown,
        }.contains(entry.value),
      );
    }
  });

  test('failed reads are never empty successes and local rejections retain their kind', () async {
    final store = ControlledPlanningStore();
    final repository = firestorePlanningRepositories(store).tasks;
    store.readError = FirebaseException(
      plugin: 'cloud_firestore',
      code: 'unavailable',
    );
    await expectLater(
      repository.list(TaskMode.campus),
      throwsA(
        isA<RepositoryFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.network,
        ),
      ),
    );
    store.writeError = StoreRejection('private details', FailureKind.conflict);
    await expectLater(
      repository.create(draft(store)),
      throwsA(
        isA<RepositoryFailure>().having(
          (e) => e.kind,
          'kind',
          FailureKind.conflict,
        ),
      ),
    );
  });

  test('pending writes neither report success nor invalidate data; duplicate submissions are ignored', () async {
    final store = ControlledPlanningStore()..writeGate = Completer<void>();
    final container = containerFor(store);
    final mutation = planningTasks.mutations(TaskMode.campus);
    container.listen(mutation, (_, _) {});
    container.listen(planningTasks.list(TaskMode.campus), (_, _) {});
    container.listen(planningTasks.list(TaskMode.personal), (_, _) {});
    await container.read(planningTasks.list(TaskMode.campus).future);
    await container.read(planningTasks.list(TaskMode.personal).future);
    final controller = container.read(mutation.notifier);
    final pending = controller.create(draft(store));
    expect(container.read(mutation).isLoading, isTrue);
    expect(container.read(mutation).asData, isNull);
    expect(await controller.create(draft(store)), isNull);
    expect(store.writes, 1);
    expect(store.reads, {TaskMode.campus: 1, TaskMode.personal: 1});
    store.writeGate!.complete();
    expect((await pending)!.documentId, 'new-record');
    await container.read(planningTasks.list(TaskMode.campus).future);
    expect(container.read(mutation).asData!.value!.documentId, 'new-record');
    expect(store.reads, {TaskMode.campus: 2, TaskMode.personal: 1});
  });

  test('lost acknowledgement shows an error without automatic replay or stale success', () async {
    final store = ControlledPlanningStore();
    final container = containerFor(store);
    final mutation = planningTasks.mutations(TaskMode.campus);
    container.listen(mutation, (_, _) {});
    final controller = container.read(mutation.notifier);
    await controller.update(store.records.whereType<TaskDocument>().first);
    store.writeError = TimeoutException('PRIVATE');
    expect(await controller.create(draft(store)), isNull);
    final failure = container.read(mutation).error! as RepositoryFailure;
    expect(failure.writeMayHaveCommitted, isTrue);
    expect(container.read(mutation).asData, isNull);
    await container.pump();
    expect(store.writes, 2);
  });

  test('a refresh failure after acknowledgement does not turn a saved write into a failure', () async {
    final store = ControlledPlanningStore();
    final container = containerFor(store);
    final mutation = planningTasks.mutations(TaskMode.campus);
    container.listen(mutation, (_, _) {});
    container.listen(planningTasks.list(TaskMode.campus), (_, _) {});
    await container.read(planningTasks.list(TaskMode.campus).future);
    store.readError = const RepositoryFailure(FailureKind.network);
    expect(
      await container.read(mutation.notifier).create(draft(store)),
      isNotNull,
    );
    await expectLater(
      container.read(planningTasks.list(TaskMode.campus).future),
      throwsA(isA<RepositoryFailure>()),
    );
    expect(container.read(mutation).asData!.value, isNotNull);
  });

  test(
    'explicit read retry transitions from error through loading to data',
    () async {
      final store = ControlledPlanningStore()
        ..readError = const RepositoryFailure(FailureKind.network);
      final container = containerFor(store);
      final provider = planningTasks.list(TaskMode.campus);
      container.listen(provider, (_, _) {});
      await expectLater(
        container.read(provider.future),
        throwsA(isA<RepositoryFailure>()),
      );
      await container.pump();
      expect(store.reads[TaskMode.campus], 1);
      store.readError = null;
      store.readGate = Completer<void>();
      container.invalidate(provider);
      expect(container.read(provider).isLoading, isTrue);
      store.readGate!.complete();
      expect(await container.read(provider.future), isNotEmpty);
    },
  );

  test('account replacement discards an old pending mutation result', () async {
    final alice = ControlledPlanningStore()..writeGate = Completer<void>();
    final container = containerFor(alice);
    final mutation = planningTasks.mutations(TaskMode.campus);
    container.listen(mutation, (_, _) {});
    final pending = container.read(mutation.notifier).create(draft(alice));
    final bob = ControlledPlanningStore('bob');
    container.updateOverrides([
      planningRepositoriesProvider.overrideWithValue(
        firestorePlanningRepositories(bob),
      ),
    ]);
    await container.pump();
    expect(container.read(mutation).asData!.value, isNull);
    alice.writeGate!.complete();
    expect(await pending, isNull);
    expect(container.read(mutation).asData!.value, isNull);
    expect(bob.writes, 0);
  });

  test('signed-out providers expose typed errors without throwing during mutation rendering', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final mutation = planningTasks.mutations(TaskMode.campus);
    container.listen(mutation, (_, _) {});
    expect(
      container.read(mutation).error,
      isA<RepositoryFailure>().having(
        (e) => e.kind,
        'kind',
        FailureKind.unauthenticated,
      ),
    );
    await expectLater(
      container.read(profileProvider.future),
      throwsA(isA<RepositoryFailure>()),
    );
  });
}
