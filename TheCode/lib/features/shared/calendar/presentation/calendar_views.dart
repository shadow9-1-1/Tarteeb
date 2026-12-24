import 'package:flutter/material.dart';

import '../../../../core/l10n/app_strings.dart';
import '../domain/calendar.dart';
import '../../tasks/domain/task_mode.dart';
import '../../reminders/domain/reminder.dart';
import '../../reminders/presentation/reminder_control.dart';
import 'schedule_span.dart';

String calendarPeriodLabel(BuildContext context, CalendarSelection selection) {
  final l = MaterialLocalizations.of(context);
  return switch (selection.view) {
    CalendarView.day => l.formatFullDate(selection.date),
    CalendarView.week =>
      '${l.formatCompactDate(selection.start)} – ${l.formatCompactDate(selection.end.subtract(const Duration(days: 1)))}',
    CalendarView.month => l.formatMonthYear(selection.date),
  };
}

/// Complete, scrollable day groups also keep week/month usable at large text.
class CalendarAgenda extends StatelessWidget {
  const CalendarAgenda({
    required this.days,
    required this.timeZone,
    required this.mode,
    super.key,
  });
  final TaskMode mode;
  final List<CalendarDay> days;
  final String timeZone;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final day in days) ...[
        const SizedBox(height: 16),
        Semantics(
          header: true,
          child: Text(
            MaterialLocalizations.of(context).formatFullDate(day.date),
            key: ValueKey('calendar-day-${day.key}'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        if (day.entries.isEmpty) Text(context.tr("No events")),
        for (final entry in day.entries)
          CalendarEntryCard(entry: entry, timeZone: timeZone, mode: mode),
      ],
    ],
  );
}

class CalendarEntryCard extends StatelessWidget {
  const CalendarEntryCard({
    required this.entry,
    required this.timeZone,
    required this.mode,
    super.key,
  });
  final CalendarEntry entry;
  final TaskMode mode;
  final String timeZone;
  @override
  Widget build(BuildContext context) {
    final l = MaterialLocalizations.of(context);
    String time(DateTime local) {
      return context.tr('{0}, {1}', [
        l.formatMediumDate(local),
        context.displayTime(local),
      ]);
    }

    String when() {
      if (entry.allDay) return context.tr("All day · {0}", [entry.detail]);
      final at = entry.at!;
      final until = entry.until;
      final start = localTimeLabel(at, timeZone, time, other: until);
      if (until == null) return start;
      return '$start – ${localTimeLabel(until, timeZone, time, other: at)}';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              when(),
              style: Theme.of(context).textTheme.titleSmall!
                  .copyWith(color: Theme.of(context).colorScheme.primary),
            ),
            const SizedBox(height: 6),
            Text(entry.title, style: Theme.of(context).textTheme.titleMedium),
            if (entry.detail.isNotEmpty && !entry.allDay) Text(entry.detail),
            ReminderControl(
              key: ValueKey('reminder-${mode.name}-${entry.identity}'),
              source: ReminderSource(
                mode: mode,
                kind: entry.kind,
                id: entry.id,
                occurrenceDate: entry.occurrenceDate,
              ),
              dateOnly: entry.allDay,
            ),
          ],
        ),
      ),
    );
  }
}

class CalendarMonthView extends StatelessWidget {
  const CalendarMonthView({required this.page, required this.onDay, super.key});
  final CalendarPage page;
  final ValueChanged<DateTime> onDay;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final expanded =
          constraints.maxWidth >= 560 &&
          MediaQuery.textScalerOf(context).scale(14) <= 24;
      if (!expanded) {
        return CalendarAgenda(
          days: page.days,
          timeZone: page.timeZone,
          mode: page.mode,
        );
      }
      final offset = page.days.first.date.weekday - 1;
      final cells = <CalendarDay?>[
        ...List<CalendarDay?>.filled(offset, null),
        ...page.days,
      ];
      while (cells.length % 7 != 0) {
        cells.add(null);
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Card(
            child: Table(
              defaultVerticalAlignment: TableCellVerticalAlignment.top,
              border: TableBorder.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
              children: [
                TableRow(
                  children: [
                    for (final day in [
                      context.tr("Mon"),
                      context.tr("Tue"),
                      context.tr("Wed"),
                      context.tr("Thu"),
                      context.tr("Fri"),
                      context.tr("Sat"),
                      context.tr("Sun"),
                    ])
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(day),
                      ),
                  ],
                ),
                for (var row = 0; row < cells.length; row += 7)
                  TableRow(
                    children: [
                      for (final day in cells.sublist(row, row + 7))
                        day == null
                            ? const SizedBox.shrink()
                            : Padding(
                                padding: const EdgeInsets.all(4),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    TextButton(
                                      onPressed: () => onDay(day.date),
                                      child: Text(
                                        MaterialLocalizations.of(context)
                                            .formatDecimal(day.date.day),
                                        semanticsLabel: context.tr(
                                          "Open {0}, {1} events",
                                          [
                                            MaterialLocalizations.of(context)
                                                .formatFullDate(day.date),
                                            day.entries.length,
                                          ],
                                        ),
                                      ),
                                    ),
                                    for (final entry in day.entries)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 6,
                                        ),
                                        child: Text(entry.title),
                                      ),
                                  ],
                                ),
                              ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            context.tr("Event details"),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          CalendarAgenda(
            mode: page.mode,
            days: page.days.where((day) => day.entries.isNotEmpty).toList(),
            timeZone: page.timeZone,
          ),
        ],
      );
    },
  );
}
