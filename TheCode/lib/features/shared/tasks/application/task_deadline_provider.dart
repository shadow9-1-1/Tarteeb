import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/state/app_clock.dart';
import '../../planning/application/planning_providers.dart';
import '../../settings/application/account_settings_view_model.dart';
import '../../settings/domain/profile_preferences.dart';
import '../domain/task.dart';
import '../domain/task_deadline.dart';
import 'task_providers.dart';

final taskOverdueProvider = Provider.autoDispose.family<bool, Task>((
  ref,
  task,
) {
  if (task.isCompleted || task.dueAt == null && task.dueDate == null) {
    return false;
  }
  final now =
      ref.watch(appNowProvider).asData?.value ?? ref.read(appClockProvider)();
  var today = now.toLocal();
  if (task.dueAt == null && ref.watch(persistentTasksEnabledProvider)) {
    final settings = ref.watch(accountSettingsStateProvider).asData?.value;
    final zone = settings?.ready == true
        ? settings!.settings.timeZone
        : ref.watch(profileProvider).asData?.value?.timeZone;
    // Do not invent a date-only overdue label before the owner's zone is known.
    if (zone == null || !ProfilePreferences.validTimeZone(zone)) return false;
    today = tz.TZDateTime.from(now, tz.getLocation(zone));
  }
  return TaskDeadline.isOverdue(task, now: now, today: today);
});
