import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/repository_error.dart';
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
  bool current() =>
      context.mounted &&
      identical(tasks, ref.read(taskRepositoryProvider)) &&
      identical(events, ref.read(personalEventSourceProvider));

  while (current()) {
    final List<Object> snapshot;
    try {
      snapshot = await Future.wait<Object>([
        tasks.fetchTasks(TaskMode.personal),
        events.read(),
      ]);
    } catch (error) {
      if (!context.mounted || !current()) return false;
      final retry = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Could not check your schedule'),
          content: Text(
            repositoryReadMessage(
              error,
              'Your draft is still here. Please retry.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep editing'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Retry check'),
            ),
          ],
        ),
      );
      if (retry != true || !context.mounted) return false;
      continue;
    }
    if (!context.mounted || !current()) return false;
    final saved = snapshot[1] as PersonalEvents;
    final schedule = PersonalSchedule(
      snapshot[0] as List<Task>,
      blocks: saved.blocks,
      habits: saved.habits,
    );
    final conflicts = schedule.forDraft(draft);
    if (conflicts.isEmpty) return true;
    final keep = await showConflictWarning(context, conflicts, zone);
    return keep && current();
  }
  return false;
}
