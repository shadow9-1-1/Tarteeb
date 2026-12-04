import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/application/planning_revision.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/reminders/application/reminder_controller.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/habit_schedule.dart';

final personalHabitRepositoryProvider = Provider<ModeRepository<HabitDocument>>(
  (ref) => ref.watch(habits.repository),
);
final personalHabitsProvider = FutureProvider.autoDispose<List<HabitDocument>>((
  ref,
) {
  ref.watch(planningRevisionProvider(TaskMode.personal));
  final repository = ref.watch(personalHabitRepositoryProvider);
  return loadRepository(() async {
    final values = await repository.list(TaskMode.personal);
    if (values.any((h) => h.metadata.ownerId != repository.ownerId)) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    final active =
        values.where((h) => !h.archived && h.mode == TaskMode.personal).toList()
          ..sort((a, b) {
            final order = a.title.compareTo(b.title);
            return order == 0 ? a.metadata.id.compareTo(b.metadata.id) : order;
          });
    return List.unmodifiable(active);
  });
}, retry: manualRepositoryRetry);

final habitActionsProvider = Provider<HabitActions>(
  (ref) => HabitActions(ref.watch(personalHabitRepositoryProvider), () async {
    if (!ref.mounted) return;
    ref.read(planningRevisionProvider(TaskMode.personal).notifier).changed();
    await ref
        .read(reminderControllerProvider)
        ?.sourceChanged(TaskMode.personal);
  }),
);

class HabitActions {
  HabitActions(this.repository, this.changed);
  final ModeRepository<HabitDocument> repository;
  final Future<void> Function() changed;
  Future<void> save(HabitDocument document, {required bool create}) async {
    if (document.metadata.ownerId != repository.ownerId) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    try {
      if (create) {
        await repository.create(document);
      } else {
        await repository.update(document);
      }
    } on RepositoryFailure catch (error) {
      if (error.kind != FailureKind.conflict && !error.writeMayHaveCommitted) {
        rethrow;
      }
      HabitDocument? saved;
      try {
        saved = await repository.fetch(document.metadata.id, TaskMode.personal);
      } catch (_) {
        // A failed reconciliation must retain the original uncertain-write flag.
        throw error;
      }
      if (saved == null || !HabitSchedule.same(saved, document)) rethrow;
    }
    await changed();
  }
}
