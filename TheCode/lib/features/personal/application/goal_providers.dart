import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/app_clock.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/personal_goal.dart';

/// Demo builds inject their own session repository. A task-only preview has
/// no planning session and must not attempt a Firestore read.
final goalRepositoryProvider = Provider<ModeRepository<GoalDocument>?>(
  (ref) => ref.watch(persistentTasksEnabledProvider)
      ? ref.watch(planningRepositoriesProvider).goals
      : null,
);

ModeRepository<GoalDocument> _repository(Ref ref) =>
    ref.watch(goalRepositoryProvider) ??
    (throw const RepositoryFailure(FailureKind.unauthenticated));

/// Ticks change date labels without rereading Firestore.
final goalTodayProvider = Provider.autoDispose<String?>((ref) {
  final settings = ref.watch(accountSettingsStateProvider).asData?.value;
  final persistent = ref.watch(accountSettingsRepositoryProvider) != null;
  if (persistent && settings?.ready != true) return null;
  final zone = settings?.ready == true ? settings!.settings.timeZone : 'UTC';
  final now =
      ref.watch(appNowProvider).asData?.value ?? ref.read(appClockProvider)();
  return CalendarCalculator.local(now, zone).toIso8601String().substring(0, 10);
});

final personalGoalsProvider = FutureProvider.autoDispose<List<GoalDocument>>(
  (ref) => loadRepository(() async {
    final repository = _repository(ref);
    final values = await repository.list(TaskMode.personal);
    if (values.any((g) => g.metadata.ownerId != repository.ownerId)) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    final goals = values.where((g) => !g.archived).toList()..sort(compareGoals);
    return List.unmodifiable(goals);
  }),
  retry: manualRepositoryRetry,
);

final goalActionsProvider = Provider<GoalActions>(
  (ref) => GoalActions(_repository(ref), () {
    if (ref.mounted) ref.invalidate(personalGoalsProvider);
  }),
);

class GoalActions {
  GoalActions(this.repository, this._refresh);
  final ModeRepository<GoalDocument> repository;
  final void Function() _refresh;

  Future<void> save(GoalDocument goal, {required bool create}) async {
    if (goal.metadata.ownerId != repository.ownerId) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    try {
      if (create) {
        await repository.create(goal);
      } else {
        await repository.update(goal);
      }
    } on RepositoryFailure catch (error) {
      if (!error.writeMayHaveCommitted && error.kind != FailureKind.conflict) {
        rethrow;
      }
      // A retry uses the original ID. Accept only an exact server match.
      GoalDocument? saved;
      try {
        saved = await repository.fetch(goal.metadata.id, TaskMode.personal);
      } catch (_) {
        throw error;
      }
      if (saved == null || !goal.matches(saved)) rethrow;
    }
    _refresh();
  }
}
