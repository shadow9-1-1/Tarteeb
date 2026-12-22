import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/domain/repository_failure.dart';
import '../../../core/state/app_clock.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/summary/application/summary_view_model.dart';
import '../../shared/summary/domain/productivity_summary.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/habit_completion.dart';
import '../domain/habit_performance.dart';
import 'habit_completion_providers.dart';

/// The live dashboard already has the owner's tasks, habits and focus receipts.
final recentPersonalSummaryProvider =
    Provider.autoDispose<AsyncValue<ProductivitySummary>>((ref) {
      final records = ref.watch(liveDashboardEnabledProvider)
          ? ref
                .watch(dashboardRecordsProvider(TaskMode.personal))
                .whenData(
                  (r) => SummaryRecords(
                    ownerId: r.ownerId,
                    mode: TaskMode.personal,
                    timeZone: r.timeZone,
                    tasks: r.tasks
                        .where((t) => !t.archived)
                        .map((t) => t.toDomain())
                        .toList(),
                    sessions: r.focus,
                    habits: r.habits,
                  ),
                )
          : ref.watch(summaryRecordsProvider(TaskMode.personal));
      return records.whenData((r) {
        final now =
            ref.watch(appNowProvider).asData?.value ??
            ref.read(appClockProvider)();
        final settings = ref.watch(accountSettingsStateProvider).asData?.value;
        final zone = settings?.ready == true
            ? settings!.settings.timeZone
            : null;
        return ProductivitySummary.compute(
          r,
          SummaryRange.lastSevenDays(now, zone ?? r.timeZone),
          timeZone: zone,
        );
      });
    }, retry: manualRepositoryRetry);

/// Reuse the same owner-bound log providers as the habit controls. A failed
/// read must never look like an unchecked day or a partial success rate.
final habitPerformanceProvider = Provider.autoDispose
    .family<AsyncValue<HabitPerformance>, ProductivitySummary>((ref, summary) {
      final now =
          ref.watch(appNowProvider).asData?.value ??
          ref.read(appClockProvider)();
      final logs = <String, List<HabitCompletion>>{};
      try {
        if (summary.mode != TaskMode.personal) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        final scheduled = HabitPerformance.compute(
          ownerId: summary.ownerId,
          range: summary.range,
          now: now,
          habits: summary.habits,
          logs: const {},
        );
        if (scheduled.rows.isEmpty) return AsyncData(scheduled);
        if (ref.watch(habitCompletionRepositoryProvider).ownerId !=
            summary.ownerId) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        var loading = false;
        for (final row in scheduled.rows) {
          final id = row.habit.metadata.id;
          final state = ref.watch(habitCompletionsProvider(id));
          if (state.hasError) {
            return AsyncError(state.error!, state.stackTrace!);
          }
          final values = state.asData?.value;
          if (values == null) {
            loading = true;
          } else {
            logs[id] = values;
          }
        }
        if (loading) return const AsyncLoading();
        return AsyncData(
          HabitPerformance.compute(
            ownerId: summary.ownerId,
            range: summary.range,
            now: now,
            habits: summary.habits,
            logs: logs,
          ),
        );
      } catch (error, stack) {
        return AsyncError(error, stack);
      }
    }, retry: manualRepositoryRetry);

void refreshHabitPerformance(WidgetRef ref) =>
    ref.invalidate(habitCompletionsProvider);
