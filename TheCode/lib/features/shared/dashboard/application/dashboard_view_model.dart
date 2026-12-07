import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/domain/repository_failure.dart';
import '../../../../core/state/app_clock.dart';

import '../../../../core/state/repository_async.dart';
import '../../planning/application/planning_revision.dart';
import '../../settings/application/account_settings_view_model.dart';
import '../../tasks/domain/task_mode.dart';
import '../domain/dashboard.dart';
import '../domain/dashboard_cache_control.dart';
import '../domain/dashboard_repository.dart';

final liveDashboardEnabledProvider = Provider<bool>((ref) => false);
final dashboardRepositoryProvider = Provider<DashboardRepository>(
  (ref) => throw StateError('Configure dashboard repository.'),
);
final dashboardClockProvider = appClockProvider;
final dashboardNowProvider = appNowProvider;
final dashboardRecordsProvider = FutureProvider.autoDispose
    .family<DashboardRecords, TaskMode>((ref, mode) {
      ref.watch(planningRevisionProvider(mode));
      return loadRepository(() async {
        final repository = ref.watch(dashboardRepositoryProvider);
        final records = await repository.read(mode);
        if (records.ownerId != repository.ownerId) {
          throw const RepositoryFailure(FailureKind.forbidden);
        }
        return records;
      });
    }, retry: manualRepositoryRetry);
final dashboardViewModelProvider = FutureProvider.autoDispose
    .family<ModeDashboard, TaskMode>((ref, mode) async {
      final records = ref.watch(dashboardRecordsProvider(mode).future);
      final now =
          ref.watch(dashboardNowProvider).asData?.value ??
          ref.read(dashboardClockProvider)();
      ref.watch(
        accountSettingsStateProvider.select(
          (state) => state.asData?.value.settings.timeZone,
        ),
      );
      final settings = ref.watch(accountSettingsViewModelProvider);
      final zone = settings?.state.ready == true
          ? settings!.state.settings.timeZone
          : null;
      return DashboardCalculator.compute(
        await records,
        mode,
        now,
        timeZone: zone,
      );
    }, retry: manualRepositoryRetry);

/// Explicit refresh and resume always request new server-confirmed records.
void refreshDashboard(WidgetRef ref, TaskMode mode) {
  final repository = ref.read(dashboardRepositoryProvider);
  if (repository is DashboardCacheControl) {
    (repository as DashboardCacheControl).invalidate(mode);
  }
  ref.invalidate(dashboardRecordsProvider(mode));
}

bool dashboardUsedCache(WidgetRef ref, TaskMode mode) {
  final repository = ref.read(dashboardRepositoryProvider);
  return repository is DashboardCacheControl &&
      (repository as DashboardCacheControl).wasCacheHit(mode);
}
