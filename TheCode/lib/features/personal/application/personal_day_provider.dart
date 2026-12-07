import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/app_clock.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/personal_day.dart';

final personalDayProvider = FutureProvider.autoDispose<PersonalDay>((
  ref,
) async {
  final records = ref.watch(dashboardRecordsProvider(TaskMode.personal).future);
  final now =
      ref.watch(appNowProvider).asData?.value ?? ref.read(appClockProvider)();
  final zone = ref.watch(
    accountSettingsStateProvider.select((state) {
      final value = state.asData?.value;
      return value?.ready == true ? value!.settings.timeZone : null;
    }),
  );
  return PersonalDayCalculator.compute(await records, now, timeZone: zone);
}, retry: manualRepositoryRetry);
