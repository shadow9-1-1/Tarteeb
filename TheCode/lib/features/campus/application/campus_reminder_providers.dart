import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/app_clock.dart';
import '../../../core/state/repository_async.dart';
import '../../shared/calendar/application/calendar_view_model.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/campus_reminders.dart';

final campusReminderWeekProvider =
    NotifierProvider.autoDispose<CampusReminderWeek, DateTime?>(
      CampusReminderWeek.new,
    );

class CampusReminderWeek extends Notifier<DateTime?> {
  @override
  DateTime? build() {
    ref.watch(
      calendarRepositoryProvider,
    ); // Discard navigation on account change.
    return null;
  }

  void select(DateTime date) => state = date;
}

final campusRemindersProvider = FutureProvider.autoDispose<CampusReminders>((
  ref,
) async {
  final records = ref.watch(calendarRecordsProvider(TaskMode.campus).future);
  final now =
      ref.watch(appNowProvider).asData?.value ?? ref.read(appClockProvider)();
  final week = ref.watch(campusReminderWeekProvider);
  final settings = ref.watch(accountSettingsStateProvider).asData?.value;
  return CampusReminderCalculator.compute(
    await records,
    now,
    weekOf: week,
    timeZone: settings?.ready == true ? settings!.settings.timeZone : null,
  );
}, retry: manualRepositoryRetry);
