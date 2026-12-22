import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task_mode.dart';

final quickNoteRepositoryProvider =
    Provider<ModeRepository<QuickNoteDocument>?>(
      (ref) => ref.watch(persistentTasksEnabledProvider)
          ? ref.watch(planningRepositoriesProvider).quickNotes
          : null,
      retry: manualRepositoryRetry,
    );

final quickNotesProvider = FutureProvider.autoDispose<List<QuickNoteDocument>>(
  (ref) => loadRepository(() async {
    final repository = ref.watch(quickNoteRepositoryProvider);
    if (repository == null) {
      throw const RepositoryFailure(FailureKind.unauthenticated);
    }
    final notes = await repository.list(TaskMode.personal);
    if (notes.any((n) => n.metadata.ownerId != repository.ownerId)) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    if (notes.any((n) => n.metadata.hasPendingTimestamps)) {
      throw const RepositoryFailure(FailureKind.invalidData);
    }
    final active = notes.where((n) => !n.archived).toList()
      ..sort((a, b) {
        final order = b.metadata.updatedAt!.compareTo(a.metadata.updatedAt!);
        return order == 0 ? a.metadata.id.compareTo(b.metadata.id) : order;
      });
    return List.unmodifiable(active);
  }),
  retry: manualRepositoryRetry,
);

/// Reuse the same ID across retries. A lost acknowledgement only counts as
/// success if a fresh read proves this exact note has already been saved.
Future<void> saveQuickNote(
  ModeRepository<QuickNoteDocument> repository,
  QuickNoteDocument draft,
) async {
  if (draft.metadata.ownerId != repository.ownerId || draft.archived) {
    throw const RepositoryFailure(FailureKind.forbidden);
  }
  try {
    if (draft.metadata.createdAt == null) {
      await repository.create(draft);
    } else {
      await repository.update(draft);
    }
  } on RepositoryFailure catch (error) {
    if (!error.writeMayHaveCommitted && error.kind != FailureKind.conflict) {
      rethrow;
    }
    QuickNoteDocument? saved;
    try {
      saved = await repository.fetch(draft.metadata.id, TaskMode.personal);
    } catch (_) {
      throw error;
    }
    if (saved == null ||
        saved.archived ||
        saved.metadata.ownerId != repository.ownerId ||
        saved.body != draft.body ||
        saved.taskId != draft.taskId) {
      rethrow;
    }
  }
}
