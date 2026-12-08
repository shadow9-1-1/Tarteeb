import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/focus/domain/focus_timer.dart';
import '../../shared/focus/application/focus_session_records.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/domain/task_repository.dart';

final personalFocusRepositoryProvider = focusSessionRepositoryProvider;
final personalFocusTasksProvider = FutureProvider.autoDispose<List<Task>>((
  ref,
) {
  final tasks = ref.watch(taskRepositoryProvider);
  return loadRepository(
    () async => List.unmodifiable(
      (await tasks.fetchTasks(TaskMode.personal))
          .where((task) => task.mode == TaskMode.personal),
    ),
  );
}, retry: manualRepositoryRetry);
final personalFocusHistoryProvider = focusSessionHistoryProvider(
  TaskMode.personal,
);

class PersonalFocusActions {
  PersonalFocusActions(this.tasks, this.sessions, this.changed);
  final TaskRepository tasks;
  final ModeRepository<FocusDocument> sessions;
  final void Function() changed;

  Future<FocusTaskLink> link(String owner, String taskId) async {
    if (owner != sessions.ownerId) {
      throw const RepositoryFailure(FailureKind.unauthenticated);
    }
    final matches = (await tasks.fetchTasks(TaskMode.personal)).where(
      (task) =>
          task.id == taskId &&
          task.mode == TaskMode.personal &&
          !task.isCompleted,
    );
    if (matches.isEmpty) throw const RepositoryFailure(FailureKind.notFound);
    return FocusTaskLink(
      sessionId: sessions.newMetadata().id,
      taskId: taskId,
      title: matches.single.title,
    );
  }

  Future<void> save(FocusTimer timer) async {
    if (timer.mode != TaskMode.personal) {
      throw const RepositoryFailure(FailureKind.invalidData);
    }
    await FocusSessionRecorder(sessions, (_) => changed()).save(timer);
  }
}

final personalFocusActionsProvider = Provider<PersonalFocusActions>(
  (ref) => PersonalFocusActions(
    ref.watch(taskRepositoryProvider),
    ref.watch(personalFocusRepositoryProvider),
    () {
      if (ref.mounted) {
        ref
            .read(planningRevisionProvider(TaskMode.personal).notifier)
            .changed();
      }
    },
  ),
  retry: manualRepositoryRetry,
);
