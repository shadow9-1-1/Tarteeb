import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/app_clock.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/domain/task_order.dart';

/// Use the dashboard's existing owner-scoped snapshot for its preview. The
/// full list can still load when an unrelated dashboard collection fails.
final suggestedOrderProvider = Provider.autoDispose
    .family<AsyncValue<TaskOrder>, bool>((ref, dashboard) {
      const mode = TaskMode.personal;
      final settings = ref.watch(accountSettingsStateProvider).asData?.value;
      final zone = settings?.ready == true ? settings!.settings.timeZone : null;
      TaskOrder rank(Iterable<Task> tasks, String timeZone) {
        final now =
            ref.watch(appNowProvider).asData?.value ??
            ref.read(appClockProvider)();
        return TaskOrder.suggest(
          tasks,
          mode: mode,
          now: now,
          timeZone: timeZone,
        );
      }

      if (dashboard && ref.watch(liveDashboardEnabledProvider)) {
        return ref
            .watch(dashboardRecordsProvider(mode))
            .whenData(
              (records) => rank(
                records.tasks
                    .where((t) => !t.archived)
                    .map((t) => t.toDomain()),
                zone ?? records.timeZone,
              ),
            );
      }
      final tasks = ref.watch(tasksProvider(mode));
      if (zone == null && ref.watch(persistentTasksEnabledProvider)) {
        final profile = ref.watch(profileProvider);
        if (profile.hasError) {
          return AsyncError(profile.error!, profile.stackTrace!);
        }
        if (profile.isLoading) return const AsyncLoading();
        final loadedZone = profile.asData?.value?.timeZone;
        if (loadedZone == null) {
          return AsyncError(
            const RepositoryFailure(FailureKind.notFound),
            StackTrace.current,
          );
        }
        return tasks.whenData((items) => rank(items, loadedZone));
      }
      return tasks.whenData((items) => rank(items, zone ?? 'UTC'));
    }, retry: manualRepositoryRetry);
