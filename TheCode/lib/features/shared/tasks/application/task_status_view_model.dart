import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/state/repository_async.dart';
import '../domain/task.dart';
import '../domain/task_mode.dart';
import 'task_actions.dart';

final taskStatusViewModelProvider = NotifierProvider.autoDispose
    .family<TaskStatusViewModel, AsyncValue<Task?>, (TaskMode, String)>(
      TaskStatusViewModel.new,
      retry: manualRepositoryRetry,
    );

/// Idle, pending, acknowledged and failed status writes are shared by every
/// control for this task. No optimistic counts, duplicate writes or auto-replay.
class TaskStatusViewModel extends Notifier<AsyncValue<Task?>> {
  TaskStatusViewModel(this.key);
  final (TaskMode, String) key;
  Object _generation = Object();

  @override
  AsyncValue<Task?> build() {
    _generation = Object();
    try {
      ref.watch(taskActionsProvider); // reset on repository/account replacement
      return const AsyncData(null);
    } catch (error, stack) {
      return AsyncError(error, stack);
    }
  }

  Future<Task?> setStatus(
    Task task,
    TaskStatus status, {
    Future<bool> Function()? confirmReopen,
  }) async {
    if (state.isLoading) return null;
    if ((task.mode, task.id) != key) {
      throw ArgumentError('Task identity mismatch.');
    }
    final generation = _generation;
    final keepAlive = ref.keepAlive();
    state = const AsyncLoading();
    try {
      final actions = ref.read(taskActionsProvider);
      if (confirmReopen != null &&
          task.isCompleted &&
          status != TaskStatus.completed) {
        final confirmed = await confirmReopen();
        if (!ref.mounted || generation != _generation) return null;
        if (!confirmed) {
          state = const AsyncData(null);
          return null;
        }
      }
      final updated = await actions.setStatus(task, status);
      if (!ref.mounted || generation != _generation) return null;
      state = AsyncData(updated);
      return updated;
    } catch (error, stack) {
      if (ref.mounted && generation == _generation) {
        state = AsyncError(error, stack);
      }
      return null;
    } finally {
      keepAlive.close();
    }
  }
}
