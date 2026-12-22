import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/app_strings.dart';
import '../../shared/calendar/application/calendar_view_model.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/calendar/domain/schedule_conflict.dart';
import '../../shared/calendar/presentation/conflict_list.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../domain/personal_schedule.dart';

class PersonalCalendarConflicts extends ConsumerWidget {
  const PersonalCalendarConflicts(this.page, {super.key});
  final CalendarPage page;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final records = ref
        .watch(calendarRecordsProvider(TaskMode.personal))
        .asData
        ?.value;
    if (records == null) return const SizedBox.shrink();
    return PersonalConflictPanel(
      conflicts: PersonalSchedule.fromRecords(records)
          .forPeriod(page.selection, page.timeZone),
      zone: page.timeZone,
    );
  }
}

class PersonalConflictPanel extends StatelessWidget {
  const PersonalConflictPanel({
    required this.conflicts,
    required this.zone,
    super.key,
  });
  final List<ScheduleConflict> conflicts;
  final String zone;

  @override
  Widget build(BuildContext context) {
    if (conflicts.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  color: colors.onErrorContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Semantics(
                    header: true,
                    liveRegion: true,
                    child: Text(
                      conflicts.length == 1
                          ? context.tr("1 schedule conflict")
                          : context.tr("{0} schedule conflicts", [
                              conflicts.length,
                            ]),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: colors.onErrorContainer,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            ConflictList(conflicts: conflicts, zone: zone),
          ],
        ),
      ),
    );
  }
}
