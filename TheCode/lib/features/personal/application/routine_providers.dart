import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/personal_routine.dart';

/// Demo builds inject their own session repository. A task-only preview has
/// no planning session and must not attempt a Firestore read.
final routineRepositoryProvider = Provider<ModeRepository<RoutineDocument>?>(
  (ref) => ref.watch(persistentTasksEnabledProvider)
      ? ref.watch(planningRepositoriesProvider).routines
      : null,
);

ModeRepository<RoutineDocument> _repository(Ref ref) =>
    ref.watch(routineRepositoryProvider) ??
    (throw const RepositoryFailure(FailureKind.unauthenticated));

final personalRoutinesProvider =
    FutureProvider.autoDispose<List<RoutineDocument>>(
      (ref) => loadRepository(() async {
        final repository = _repository(ref);
        final values = await repository.list(TaskMode.personal);
        if (values.any((g) => g.metadata.ownerId != repository.ownerId)) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        final routines = values.where((g) => !g.archived).toList()
          ..sort(compareRoutines);
        return List.unmodifiable(routines);
      }),
      retry: manualRepositoryRetry,
    );

final routineActionsProvider = Provider<RoutineActions>(
  (ref) => RoutineActions(_repository(ref), () {
    if (ref.mounted) ref.invalidate(personalRoutinesProvider);
  }),
);

class RoutineActions {
  RoutineActions(this.repository, this._refresh);
  final ModeRepository<RoutineDocument> repository;
  final void Function() _refresh;

  Future<void> save(RoutineDocument routine, {required bool create}) async {
    if (routine.metadata.ownerId != repository.ownerId || routine.archived) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    try {
      if (create) {
        await repository.create(routine);
      } else {
        await repository.update(routine);
      }
    } on RepositoryFailure catch (error) {
      if (!error.writeMayHaveCommitted && error.kind != FailureKind.conflict) {
        rethrow;
      }
      // A retry uses the original ID. Accept only an exact server match.
      RoutineDocument? saved;
      try {
        saved = await repository.fetch(routine.metadata.id, TaskMode.personal);
      } catch (_) {
        throw error;
      }
      if (saved == null || !routine.matches(saved)) rethrow;
    }
    _refresh();
  }
}
