import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/domain/repository_failure.dart';
import '../../../../core/state/repository_async.dart';
import '../../planning/application/planning_providers.dart';
import '../../planning/application/planning_revision.dart';
import '../../planning/domain/planning_document.dart';
import '../../planning/domain/planning_repository.dart';
import '../../tasks/domain/task_mode.dart';
import '../domain/focus_timer.dart';

final focusSessionRepositoryProvider = Provider<ModeRepository<FocusDocument>>(
  (ref) => ref.watch(focusSessions.repository),
  retry: manualRepositoryRetry,
);

final focusSessionHistoryProvider = FutureProvider.autoDispose
    .family<List<FocusDocument>, TaskMode>((ref, mode) async {
      ref.watch(planningRevisionProvider(mode));
      final repository = ref.watch(focusSessionRepositoryProvider);
      return loadRepository(() async {
        final entries = await repository.list(mode);
        if (entries.any(
          (entry) =>
              entry.metadata.ownerId != repository.ownerId ||
              entry.mode != mode,
        )) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        final result = entries.where((entry) => !entry.archived).toList()
          ..sort((a, b) => b.endedAt.compareTo(a.endedAt));
        return List.unmodifiable(result);
      });
    }, retry: manualRepositoryRetry);

/// A durable receipt ID is allocated before timing starts. Create-only storage
/// and exact reconciliation make repeated completion or uncertain replies safe.
class FocusSessionRecorder {
  FocusSessionRecorder(this.sessions, this.changed);
  final ModeRepository<FocusDocument> sessions;
  final void Function(TaskMode) changed;

  Future<void> save(FocusTimer timer) async {
    if (timer.owner != sessions.ownerId) {
      throw const RepositoryFailure(FailureKind.unauthenticated);
    }
    if (timer.phase != FocusPhase.focus || !timer.pendingRecord) {
      throw const RepositoryFailure(FailureKind.invalidData);
    }
    final document = FocusDocument(
      metadata: DocumentMetadata(id: timer.sessionId!, ownerId: timer.owner),
      mode: timer.mode,
      taskId: timer.taskLink?.taskId,
      courseId: timer.studyLink?.courseId,
      studySessionId: timer.studyLink?.id,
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
        saved = await sessions.fetch(document.metadata.id, timer.mode);
      } catch (_) {
        throw error;
      }
      if (saved == null ||
          saved.archived ||
          saved.metadata.ownerId != timer.owner ||
          saved.mode != timer.mode ||
          saved.taskId != document.taskId ||
          saved.courseId != document.courseId ||
          saved.studySessionId != document.studySessionId ||
          saved.startedAt != document.startedAt ||
          saved.endedAt != document.endedAt ||
          saved.durationSeconds != document.durationSeconds) {
        rethrow;
      }
    }
    changed(timer.mode);
  }
}

final focusSessionRecorderProvider = Provider<FocusSessionRecorder>(
  (ref) =>
      FocusSessionRecorder(ref.watch(focusSessionRepositoryProvider), (mode) {
        if (ref.mounted) {
          ref.read(planningRevisionProvider(mode).notifier).changed();
        }
      }),
);
