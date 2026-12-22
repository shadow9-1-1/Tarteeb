import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/lazy_sections.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/tasks/domain/task_deadline.dart';
import '../application/campus_providers.dart';
import '../application/timetable_providers.dart';
import '../domain/meeting_form.dart';
import '../domain/timetable.dart';
import 'schedule_warnings.dart';
import 'schedule_import_dialog.dart';

class TimetableScreen extends ConsumerStatefulWidget {
  const TimetableScreen({this.week, super.key});
  final DateTime? week;

  @override
  ConsumerState<TimetableScreen> createState() => _TimetableScreenState();
}

class _TimetableScreenState extends ConsumerState<TimetableScreen> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refresh);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _refresh() {
    if (ref.read(liveDashboardEnabledProvider)) {
      ref.invalidate(timetableRecordsProvider);
    } else {
      ref.invalidate(campusDataProvider);
    }
  }

  Future<void> _openCourse(String id) async {
    await context.push(
      '/campus/courses/${Uri.encodeComponent(id)}',
      extra: 'timetable',
    );
    if (mounted) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final sample = !ref.watch(liveDashboardEnabledProvider);
    final theme = Theme.of(context);
    // Keep the seven day groups and week controls in one scrollable section,
    // including while an offstage Campus branch is being refreshed.
    return sectionBox(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                onPressed: () => context.go('/campus'),
                icon: const Icon(Icons.arrow_back),
                label: Text(context.tr("Campus dashboard")),
              ),
              TextButton(
                onPressed: () => context.go('/campus/courses'),
                child: Text(context.tr("Courses")),
              ),
              if (!sample)
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(context.tr('Import schedule')),
                  onPressed: () async {
                    final week = await showDialog<DateTime>(
                      context: context,
                      barrierDismissible: false,
                      builder: (_) => const ScheduleImportDialog(),
                    );
                    if (context.mounted && week != null) {
                      context.go(timetableLocation(week));
                    }
                  },
                ),
              if (!sample)
                TextButton(
                  onPressed: () => context.go('/campus/study-slots'),
                  child: Text(context.tr("Find study time")),
                ),
              IconButton(
                tooltip: context.tr("Refresh timetable"),
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            child: Text(
              context.tr("Weekly timetable"),
              style: theme.textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: 12),
          RepositoryStateView(
            state: ref.watch(timetableProvider(widget.week)),
            loadingLabel: context.tr("Loading timetable"),
            errorMessage: context.tr(
              "The timetable could not be loaded. Please try again.",
            ),
            onRetry: _refresh,
            builder: (table) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _WeekControls(table: table, sample: sample),
                if (!sample && table.conflicts.isEmpty)
                  Text(context.tr("No schedule conflicts this week."))
                else if (!sample)
                  Card(
                    color: theme.colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              table.conflicts.length == 1
                                  ? context.tr("1 schedule conflict")
                                  : context.tr("{0} schedule conflicts", [
                                      table.conflicts.length,
                                    ]),
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: theme.colorScheme.onErrorContainer,
                              ),
                            ),
                          ),
                          ConflictList(
                            key: ValueKey(table.week.start),
                            conflicts: table.conflicts,
                            zone: table.timeZone,
                          ),
                        ],
                      ),
                    ),
                  ),
                if (table.isEmpty)
                  AppEmptyState(
                    icon: Icons.event_available_outlined,
                    title: context.tr("No classes this week"),
                    message: sample
                        ? context.tr(
                            "Return to the sample week to see the example classes.",
                          )
                        : context.tr(
                            "Choose another week or add a weekly meeting in Courses.",
                          ),
                  )
                else
                  for (final day in table.days)
                    _day(context, day, !sample && day.date == table.today),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _day(BuildContext context, TimetableDay day, bool today) {
    final theme = Theme.of(context);
    final date = MaterialLocalizations.of(context)
        .formatShortMonthDay(day.date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Semantics(
          header: true,
          child: Text(
            '${context.tr(meetingDays[day.date.weekday - 1])} · $date${today ? context.tr(" · Today") : ''}',
            key: ValueKey('timetable-day-${TaskDeadline.dateKey(day.date)}'),
            style: theme.textTheme.titleMedium?.copyWith(
              color: today ? theme.colorScheme.primary : null,
            ),
          ),
        ),
        if (day.entries.isEmpty)
          Text(
            context.tr("No classes"),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        for (final entry in day.entries)
          Padding(
            key: ValueKey('timetable-${entry.occurrence.identity}'),
            padding: const EdgeInsets.only(top: 8),
            child: _ClassCard(
              entry: entry,
              day: day.date,
              onTap: () => _openCourse(entry.course.metadata.id),
            ),
          ),
      ],
    );
  }
}

class _WeekControls extends StatelessWidget {
  const _WeekControls({required this.table, required this.sample});
  final Timetable table;
  final bool sample;

  @override
  Widget build(BuildContext context) {
    final week = table.week;
    final previous = week.move(-1), next = week.move(1);
    final dates = MaterialLocalizations.of(context);
    final first = table.days.first.date, last = table.days.last.date;
    final start = first.year == last.year
        ? dates.formatShortMonthDay(first)
        : dates.formatShortDate(first);
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Semantics(
            liveRegion: true,
            header: true,
            child: Text(
              '$start – ${dates.formatShortDate(last)}',
              style: theme.textTheme.titleLarge,
            ),
          ),
          Text(
            '${sample ? context.tr("Sample schedule · ") : ''}${table.timeZone}',
          ),
          Wrap(
            spacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton.filledTonal(
                tooltip: context.tr("Previous week"),
                onPressed: previous == null
                    ? null
                    : () => context.go(timetableLocation(previous.start)),
                icon: const Icon(Icons.chevron_left),
              ),
              TextButton(
                onPressed: () => context.go(timetableLocation()),
                child: Text(
                  sample ? context.tr("Sample week") : context.tr("This week"),
                ),
              ),
              IconButton.filledTonal(
                tooltip: context.tr("Next week"),
                onPressed: next == null
                    ? null
                    : () => context.go(timetableLocation(next.start)),
                icon: const Icon(Icons.chevron_right),
              ),
              IconButton(
                tooltip: context.tr("Go to date"),
                icon: const Icon(Icons.calendar_today_outlined),
                onPressed: () async {
                  final selected = await showDatePicker(
                    context: context,
                    initialDate: first,
                    currentDate: table.today,
                    firstDate: DateTime(1),
                    lastDate: DateTime(9999, 12, 31),
                    helpText: context.tr("Choose a date in the week"),
                  );
                  if (selected != null && context.mounted) {
                    context.go(timetableLocation(selected));
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ClassCard extends StatelessWidget {
  const _ClassCard({
    required this.entry,
    required this.day,
    required this.onTap,
  });
  final TimetableEntry entry;
  final DateTime day;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final course = entry.course, meeting = entry.meeting;
    final kind = context.tr(meeting.meetingKind.label);
    final title = entry.occurrence.title;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final time = Text(
      entry.hoursOn(day),
      style: theme.textTheme.titleMedium?.copyWith(color: colors.primary),
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text(
          '${course.code} · ${course.title}',
          style: theme.textTheme.titleMedium,
        ),
        if (title != '${course.code} · $kind' &&
            title != course.title &&
            title != kind)
          Text(title),
        Text(
          [
            kind,
            if (meeting.room.isNotEmpty) meeting.room,
            course.term,
          ].join(' · '),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: BorderDirectional(
              start: BorderSide(
                color: Color(
                  int.parse('FF${course.color.substring(1)}', radix: 16),
                ),
                width: 5,
              ),
            ),
          ),
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) =>
                      constraints.maxWidth >= 520 &&
                          MediaQuery.textScalerOf(context).scale(16) <= 20
                      ? Row(
                          spacing: 24,
                          children: [
                            time,
                            Expanded(child: details),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [time, details],
                        ),
                ),
              ),
              Icon(
                Icons.chevron_right,
                semanticLabel: context.tr("Open course"),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
