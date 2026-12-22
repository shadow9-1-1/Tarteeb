import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/calendar/domain/calendar.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/tasks/domain/task_deadline.dart';
import '../application/timetable_providers.dart';
import '../domain/meeting_form.dart';
import '../domain/schedule_conflicts.dart';

/// Read a fresh schedule before saving. Consent is scoped to this draft and
/// account, and a cancelled warning leaves all editor inputs intact.
Future<bool> confirmCampusSchedule(
  BuildContext context,
  WidgetRef ref,
  List<ScheduleConflict> Function(CampusSchedule) check,
) async {
  final repositories = ref.read(planningRepositoriesProvider);
  bool current() =>
      context.mounted &&
      identical(repositories, ref.read(planningRepositoriesProvider));
  final records = await loadCampusSchedule(repositories);
  if (!context.mounted || !current()) return false;
  final conflicts = check(CampusSchedule(records));
  if (conflicts.isEmpty) return true;
  final keep = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: const Text('Schedule conflict'),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'These times overlap. Adjust the schedule or keep both activities.',
          ),
          ConflictList(conflicts: conflicts, zone: records.timeZone),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Adjust time'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Keep both'),
        ),
      ],
    ),
  );
  return keep == true && current();
}

Future<bool> confirmCampusTask(
  BuildContext context,
  WidgetRef ref,
  String? id,
  String title,
  DateTime start,
  DateTime end,
) => confirmCampusSchedule(
  context,
  ref,
  (schedule) => schedule.forInterval(
    CalendarEntry(
      id: id ?? '',
      kind: CalendarEntryKind.task,
      title: title,
      at: start,
      until: end,
    ),
  ),
);

class ConflictList extends StatefulWidget {
  const ConflictList({required this.conflicts, required this.zone, super.key});
  final List<ScheduleConflict> conflicts;
  final String zone;
  @override
  State<ConflictList> createState() => _ConflictListState();
}

class _ConflictListState extends State<ConflictList> {
  int _limit = 3;
  String _time(DateTime instant) {
    final time = CalendarCalculator.local(instant, widget.zone);
    final clock = meetingTime(time.hour * 60 + time.minute);
    return '${TaskDeadline.dateKey(time)} $clock';
  }

  String _span(ScheduleConflict conflict) {
    final from = _time(conflict.start);
    final end = _time(conflict.end);
    return '$from–${from.substring(0, 10) == end.substring(0, 10) ? end.substring(11) : end}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final conflicts = widget.conflicts;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final conflict in conflicts.take(_limit))
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_span(conflict)} · ${widget.zone}',
                  style: theme.textTheme.titleSmall,
                ),
                Text(conflict.first.title),
                Text(conflict.second.title),
              ],
            ),
          ),
        if (conflicts.length > _limit)
          TextButton(
            onPressed: () => setState(() => _limit += 10),
            child: Text('Show more conflicts (${conflicts.length - _limit})'),
          ),
      ],
    );
  }
}
