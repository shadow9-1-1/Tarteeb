import 'package:flutter/material.dart';

import '../../tasks/domain/task_deadline.dart';
import '../domain/calendar.dart';
import '../domain/schedule_conflict.dart';

Future<bool> showConflictWarning(
  BuildContext context,
  List<ScheduleConflict> conflicts,
  String zone,
) async {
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
          ConflictList(conflicts: conflicts, zone: zone),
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
  return keep == true;
}

class ConflictList extends StatefulWidget {
  const ConflictList({required this.conflicts, required this.zone, super.key});
  final List<ScheduleConflict> conflicts;
  final String zone;
  @override
  State<ConflictList> createState() => _ConflictListState();
}

class _ConflictListState extends State<ConflictList> {
  int _limit = 3;
  String _span(ScheduleConflict conflict) {
    final from = CalendarCalculator.local(conflict.start, widget.zone);
    final to = CalendarCalculator.local(conflict.end, widget.zone);
    String two(int n) => n.toString().padLeft(2, '0');
    String clock(DateTime time) {
      final seconds = from.second != 0 || to.second != 0
          ? ':${two(time.second)}'
          : '';
      final wall = '${two(time.hour)}:${two(time.minute)}$seconds';
      if (from.timeZoneOffset == to.timeZoneOffset) return wall;
      // A clock change can make a positive interval look reversed.
      final minutes = time.timeZoneOffset.inMinutes;
      final sign = minutes < 0 ? '-' : '+';
      return '$wall UTC$sign${two(minutes.abs() ~/ 60)}:${two(minutes.abs() % 60)}';
    }

    final first = TaskDeadline.dateKey(from);
    final last = TaskDeadline.dateKey(to);
    final endDate = first == last ? '' : '$last ';
    return '$first ${clock(from)}–$endDate${clock(to)}';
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
