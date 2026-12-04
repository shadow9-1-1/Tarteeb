import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/habit_completion.dart';

/// Bootstrap supplies storage bound to the active login or offline demo.
final habitCompletionRepositoryProvider = Provider<HabitCompletionRepository>(
  (ref) => throw const RepositoryFailure(FailureKind.unauthenticated),
  retry: manualRepositoryRetry,
);
final habitCompletionsProvider = FutureProvider.autoDispose
    .family<List<HabitCompletion>, String>((ref, id) {
      ref.watch(planningRevisionProvider(TaskMode.personal));
      final repository = ref.watch(habitCompletionRepositoryProvider);
      return loadRepository(() async {
        final logs = await repository.list(id);
        if (logs.any(
          (log) => log.ownerId != repository.ownerId || log.habitId != id,
        )) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        return List.unmodifiable(logs);
      });
    }, retry: manualRepositoryRetry);
