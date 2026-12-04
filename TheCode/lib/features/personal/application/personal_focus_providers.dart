import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/focus/domain/focus_timer.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/domain/task_repository.dart';

final personalFocusRepositoryProvider = Provider<ModeRepository<FocusDocument>>(
  (ref) => ref.watch(focusSessions.repository),
  retry: manualRepositoryRetry,
);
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
final personalFocusHistoryProvider =
    FutureProvider.autoDispose<List<FocusDocument>>((ref) {
      ref.watch(planningRevisionProvider(TaskMode.personal));
      final repository = ref.watch(personalFocusRepositoryProvider);
      return loadRepository(() async {
        final entries = await repository.list(TaskMode.personal);
        if (entries.any(
          (entry) =>
              entry.metadata.ownerId != repository.ownerId ||
              entry.mode != TaskMode.personal,
        )) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        final result =
            entries
                .where((entry) => !entry.archived && entry.taskId != null)
                .toList()
              ..sort((a, b) => b.endedAt.compareTo(a.endedAt));
        return List.unmodifiable(result);
      });
    }, retry: manualRepositoryRetry);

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
    if (timer.owner != sessions.ownerId) {
      throw const RepositoryFailure(FailureKind.unauthenticated);
    }
    if (timer.mode != TaskMode.personal ||
        timer.phase != FocusPhase.focus ||
        !timer.pendingRecord) {
      throw const RepositoryFailure(FailureKind.invalidData);
    }
    final document = FocusDocument(
      metadata: DocumentMetadata(
        id: timer.taskLink!.sessionId,
        ownerId: timer.owner,
      ),
      mode: TaskMode.personal,
      taskId: timer.taskLink!.taskId,
      startedAt: timer.startedAt!,
      endedAt: timer.endedAt!,
      durationSeconds: timer.focusedMilliseconds! ~/ 1000,
    );
    try {
      await sessions.create(document);
    } on RepositoryFailure catch (error) {
      if (error.kind != FailureKind.conflict && !error.writeMayHaveCommitted) {
        rethrow;
      }
      FocusDocument? saved;
      try {
        saved = await sessions.fetch(document.metadata.id, TaskMode.personal);
      } catch (_) {
        throw error;
      }
      if (saved == null ||
          saved.taskId != document.taskId ||
          saved.startedAt != document.startedAt ||
          saved.endedAt != document.endedAt ||
          saved.durationSeconds != document.durationSeconds) {
        rethrow;
      }
    }
    changed();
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
