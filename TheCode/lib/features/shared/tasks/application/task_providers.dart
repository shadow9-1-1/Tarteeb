import '../../../../core/state/repository_async.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/task.dart';
import '../domain/task_mode.dart';
import '../domain/task_repository.dart';
import '../../planning/application/planning_revision.dart';
import '../../settings/application/personal_today_provider.dart';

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
    final repo = ref.watch(taskRepositoryProvider);
    return loadRepository(() async {
      final tasks = await repo.fetchTasks(mode);
      if (!ref.mounted ||
          mode != TaskMode.personal ||
          !tasks.any((t) => t.repeat != null)) {
        return tasks;
      }
      final today = ref.watch(personalTodayProvider);
      if (today == null) return tasks;
      return List<Task>.unmodifiable(tasks.map((t) => t.onDay(today)));
    });
  },
  // Show a stable error with explicit retry instead of hidden background retries.
  retry: manualRepositoryRetry,
);
