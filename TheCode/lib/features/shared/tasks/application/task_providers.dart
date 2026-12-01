import '../../../../core/state/repository_async.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/task.dart';
import '../domain/task_mode.dart';
import '../domain/task_repository.dart';
import '../../planning/application/planning_revision.dart';

final persistentTasksEnabledProvider = Provider<bool>((ref) => false);

final taskProvider = Provider.autoDispose
    .family<AsyncValue<Task?>, (TaskMode, String)>(
      (ref, key) => ref.watch(tasksProvider(key.$1)).whenData<Task?>((tasks) {
        for (final task in tasks) {
          if (task.id == key.$2) return task;
        }
        return null;
      }),
    );

final taskRepositoryProvider = Provider<TaskRepository>(
  (ref) =>
      throw StateError('Configure TaskRepository at the app composition root.'),
);

final tasksProvider = FutureProvider.autoDispose.family<List<Task>, TaskMode>(
  (ref, mode) {
    ref.watch(planningRevisionProvider(mode));
    return loadRepository(
      () => ref.watch(taskRepositoryProvider).fetchTasks(mode),
    );
  },
  // Show a stable error with explicit retry instead of hidden background retries.
  retry: manualRepositoryRetry,
);
