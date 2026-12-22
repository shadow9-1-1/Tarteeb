import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task_mode.dart';

/// Demo builds inject session storage at bootstrap. Task-only previews have
/// no calendar writer and can still display their task schedules.
final timeBlockRepositoryProvider = Provider<ModeRepository<CalendarDocument>?>(
  (ref) => ref.watch(persistentTasksEnabledProvider)
      ? ref.watch(calendarEvents.repository)
      : null,
);

final personalBlocksProvider =
    FutureProvider.autoDispose<List<CalendarDocument>>((ref) {
      ref.watch(planningRevisionProvider(TaskMode.personal));
      return loadRepository(() async {
        final repository = ref.watch(timeBlockRepositoryProvider);
        if (repository == null) return const <CalendarDocument>[];
        final records = await repository.list(TaskMode.personal);
        if (records.any((e) => e.metadata.ownerId != repository.ownerId)) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        return List.unmodifiable(
          records.where(
            (e) =>
                e.mode == TaskMode.personal &&
                !e.archived &&
                e.sourceType == null,
          ),
        );
      });
    }, retry: manualRepositoryRetry);

/// A single form keeps its document ID across retries, even when a server
/// acknowledgement is lost. Never overwrite an existing, different event.
class TimeBlockDraft {
  TimeBlockDraft(this.repository);
  final ModeRepository<CalendarDocument> repository;
  DocumentMetadata? _metadata;

  static String? validateTitle(String? input) {
    final title = input?.trim() ?? '';
    if (title.isEmpty) return 'Enter a title.';
    if (title.length > 160) return 'Use at most 160 characters.';
    return null;
  }

  Future<void> create({
    required String title,
    required DateTime start,
    required DateTime end,
    required String zone,
  }) async {
    final block = CalendarDocument(
      metadata: _metadata ??= repository.newMetadata(),
      mode: TaskMode.personal,
      title: title.trim(),
      startsAt: start,
      endsAt: end,
      timeZone: zone,
    );
    try {
      await repository.create(block);
    } on RepositoryFailure catch (error) {
      if (!error.writeMayHaveCommitted && error.kind != FailureKind.conflict) {
        rethrow;
      }
      CalendarDocument? saved;
      try {
        saved = await repository.fetch(block.metadata.id, TaskMode.personal);
      } catch (_) {
        throw error;
      }
      if (saved == null ||
          saved.metadata.ownerId != repository.ownerId ||
          saved.metadata.id != block.metadata.id ||
          saved.fields.length != block.fields.length ||
          saved.fields.entries.any(
            (field) => block.fields[field.key] != field.value,
          )) {
        rethrow;
      }
    }
  }
}
