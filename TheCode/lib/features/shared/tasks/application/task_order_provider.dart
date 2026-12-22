import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/domain/repository_failure.dart';
import '../../../../core/state/app_clock.dart';
import '../../../../core/state/repository_async.dart';
import '../../dashboard/application/dashboard_view_model.dart';
import '../../planning/application/planning_providers.dart';
import '../../settings/application/account_settings_view_model.dart';
import '../domain/task.dart';
import '../domain/task_mode.dart';
import '../domain/task_order.dart';
import 'task_providers.dart';

/// Use the dashboard's existing owner-scoped snapshot for its preview. The
/// full list can still load when an unrelated dashboard collection fails.
final taskOrderProvider = Provider.autoDispose
    .family<AsyncValue<TaskOrder>, ({TaskMode mode, bool dashboard})>((
      ref,
      source,
    ) {
      final mode = source.mode;
      final settings = ref.watch(accountSettingsStateProvider).asData?.value;
      final zone = settings?.ready == true ? settings!.settings.timeZone : null;
      TaskOrder rank(Iterable<Task> tasks, String timeZone) {
        // Tick on resume and every minute. A manual refresh must also see
        // a deadline that passed between ticks.
        ref.watch(appNowProvider);
        final now = ref.watch(appClockProvider)();
        return TaskOrder.suggest(
          tasks,
          mode: mode,
          now: now,
          timeZone: timeZone,
        );
      }

      if (source.dashboard && ref.watch(liveDashboardEnabledProvider)) {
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
