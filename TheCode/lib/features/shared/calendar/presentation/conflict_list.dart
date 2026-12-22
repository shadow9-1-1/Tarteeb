import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/repository_error.dart';
import '../../tasks/domain/task_deadline.dart';
import '../application/schedule_review.dart';
import '../domain/calendar.dart';
import '../domain/schedule_conflict.dart';

Future<bool> reviewSchedule(
  BuildContext context, {
  required bool Function() isCurrent,
  required Future<ScheduleReview?> Function() read,
}) => ScheduleReview.confirm(
  isCurrent: () => context.mounted && isCurrent(),
  read: read,
  ask: (review, changed) => showConflictWarning(
    context,
    review.conflicts,
    review.zone,
    changed: changed,
  ),
  retry: (error) async {
    final retry = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(context.tr("Could not check your schedule")),
        content: Text(
          repositoryReadMessage(
            error,
            context.tr("Your draft is still here. Please retry."),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr("Keep editing")),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr("Retry check")),
          ),
        ],
      ),
    );
    return retry == true;
  },
);

Future<bool> showConflictWarning(
  BuildContext context,
  List<ScheduleConflict> conflicts,
  String zone, {
  bool changed = false,
}) async {
  final keep = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(context.tr("Schedule conflict")),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (changed)
            Text(
              context.tr(
                "Your schedule changed. Review the updated conflicts.",
              ),
            ),
          Text(
            context.tr("“{0}” overlaps {1}.", [
              conflicts.first.first.title,
              conflicts.length == 1
                  ? context.tr('this event')
                  : context.tr('{0} events', [conflicts.length]),
            ]),
          ),
          ConflictList(conflicts: conflicts, zone: zone, proposed: true),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(context.tr("Adjust time")),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(
            conflicts.length == 1
                ? context.tr("Keep both")
                : context.tr("Keep all"),
          ),
        ),
      ],
    ),
  );
  return keep == true;
}

class ConflictList extends StatefulWidget {
  const ConflictList({
    required this.conflicts,
    required this.zone,
    this.proposed = false,
    super.key,
  });
  final List<ScheduleConflict> conflicts;
  final bool proposed;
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
                if (!widget.proposed) Text(conflict.first.title),
                Text(
                  conflict.second.title,
                  style: widget.proposed ? theme.textTheme.titleMedium : null,
                ),
              ],
            ),
          ),
        if (conflicts.length > _limit)
          TextButton(
            onPressed: () => setState(() => _limit += 10),
            child: Text(
              context.tr("Show more conflicts ({0})", [
                conflicts.length - _limit,
              ]),
            ),
          ),
      ],
    );
  }
}
