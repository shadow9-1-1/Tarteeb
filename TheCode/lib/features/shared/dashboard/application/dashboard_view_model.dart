import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/state/repository_async.dart';
import '../../planning/application/planning_revision.dart';
import '../../settings/application/account_settings_view_model.dart';
import '../../tasks/domain/task_mode.dart';
import '../domain/dashboard.dart';
import '../domain/dashboard_repository.dart';

final liveDashboardEnabledProvider = Provider<bool>((ref) => false);
final dashboardRepositoryProvider = Provider<DashboardRepository>(
  (ref) => throw StateError('Configure dashboard repository.'),
);
final dashboardClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);
final dashboardNowProvider = StreamProvider.autoDispose<DateTime>((ref) {
  final clock = ref.watch(dashboardClockProvider);
  final controller = StreamController<DateTime>()..add(clock());
  final timer = Timer.periodic(
    const Duration(minutes: 1),
    (_) => controller.add(clock()),
  );
  ref.onDispose(() {
    timer.cancel();
    unawaited(controller.close());
  });
  return controller.stream;
});
final dashboardRecordsProvider = FutureProvider.autoDispose
    .family<DashboardRecords, TaskMode>((ref, mode) {
      ref.watch(planningRevisionProvider(mode));
      return loadRepository(
        () => ref.watch(dashboardRepositoryProvider).read(mode),
      );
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
