import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/calendar/application/schedule_review.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/calendar/presentation/conflict_list.dart';
import '../../shared/settings/application/account_settings_view_model.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/time_block_providers.dart';
import '../domain/personal_schedule.dart';

Future<bool> confirmPersonalTask(
  BuildContext context,
  WidgetRef ref,
  String? id,
  String title,
  DateTime start,
  DateTime end,
) {
  final settings = ref.read(accountSettingsStateProvider).asData?.value;
  return confirmPersonalSchedule(
    context,
    ref,
    CalendarEntry(
      id: id ?? '',
      kind: CalendarEntryKind.task,
      title: title,
      at: start,
      until: end,
    ),
    settings?.ready == true ? settings!.settings.timeZone : 'UTC',
  );
}

/// Read independently of the view providers so checking a draft never tears
/// down its editor. A warning authorizes only this draft in the same session.
Future<bool> confirmPersonalSchedule(
  BuildContext context,
  WidgetRef ref,
  CalendarEntry draft,
  String zone,
) async {
  final tasks = ref.read(taskRepositoryProvider);
  final events = ref.read(personalEventSourceProvider);
  return reviewSchedule(
    context,
    isCurrent: () =>
        identical(tasks, ref.read(taskRepositoryProvider)) &&
        identical(events, ref.read(personalEventSourceProvider)),
    read: () async {
      final snapshot = await Future.wait<Object>([
        tasks.fetchTasks(TaskMode.personal),
        events.read(),
      ]);
      final saved = snapshot[1] as PersonalEvents;
      final schedule = PersonalSchedule(
        snapshot[0] as List<Task>,
        blocks: saved.blocks,
        habits: saved.habits,
      );
      return ScheduleReview(zone, schedule.forDraft(draft));
    },
  );
}
