import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/repository_state_view.dart';
import '../../tasks/domain/task_mode.dart';
import '../../holidays/presentation/public_holidays_panel.dart';
import '../../tasks/presentation/task_navigation.dart';
import '../application/calendar_view_model.dart';
import '../domain/calendar.dart';
import '../domain/free_intervals.dart';
import 'calendar_views.dart';
import 'free_intervals_dialog.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({
    required this.mode,
    required this.busyEntries,
    this.periodAction,
    this.periodSummary,
    super.key,
  });
  final TaskMode mode;
  final BusyEntries busyEntries;
  final Widget Function(CalendarPage page)? periodSummary;
  final Widget Function(CalendarPage page, ValueChanged<DateTime> select)?
  periodAction;
  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  void _refresh() => ref.invalidate(calendarRecordsProvider(widget.mode));
  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton.icon(
                  onPressed: () => context.go('/${widget.mode.name}'),
                  icon: const Icon(Icons.arrow_back),
                  label: Text('${TaskNavigation.label(widget.mode)} dashboard'),
                ),
              ),
              Semantics(
                header: true,
                child: Text(
                  '${TaskNavigation.label(widget.mode)} calendar',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh calendar'),
                ),
              ),
              PublicHolidaysPanel(mode: widget.mode),
              RepositoryStateView(
                state: ref.watch(calendarPageProvider(widget.mode)),
                loadingLabel: 'Loading calendar',
                errorMessage: 'Calendar could not be loaded. Please try again.',
                retryLabel: 'Retry calendar',
                onRetry: _refresh,
                builder: (page) => _content(context, page),
              ),
            ],
          ),
        ),
      ),
    ),
  );
  Widget _content(BuildContext context, CalendarPage page) {
    final selection = page.selection;
    final model = ref.read(calendarSelectionProvider(widget.mode).notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Time zone: ${page.timeZone}'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              icon: const Icon(Icons.event_available_outlined),
              label: const Text('Find free time'),
              onPressed: () =>
                  showFreeIntervals(context, ref, page, widget.busyEntries),
            ),
            if (widget.periodAction case final buildAction?)
              buildAction(page, (date) => model.select(date, selection.view)),
            for (final view in CalendarView.values)
              ChoiceChip(
                label: Text(switch (view) {
                  CalendarView.day => 'Day',
                  CalendarView.week => 'Week',
                  CalendarView.month => 'Month',
                }),
                selected: selection.view == view,
                onSelected: (_) => model.select(selection.date, view),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          header: true,
          child: Text(
            calendarPeriodLabel(context, selection),
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            IconButton(
              tooltip: 'Previous ${selection.view.name}',
              onPressed: selection.move(-1) == null
                  ? null
                  : () => model.move(selection, -1),
              icon: const Icon(Icons.chevron_left),
            ),
            TextButton(
              onPressed: () => model.today(page.timeZone, selection.view),
              child: const Text('Today'),
            ),
            TextButton(
              onPressed: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: DateTime(
                    selection.date.year,
                    selection.date.month,
                    selection.date.day,
                  ),
                  firstDate: DateTime(1),
                  lastDate: DateTime(9999, 12, 31),
                  helpText: 'Go to date',
                );
                if (date != null && context.mounted) {
                  model.select(date, selection.view);
                }
              },
              child: const Text('Go to date'),
            ),
            IconButton(
              tooltip: 'Next ${selection.view.name}',
              onPressed: selection.move(1) == null
                  ? null
                  : () => model.move(selection, 1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        if (widget.periodSummary case final summary?) summary(page),
        if (page.isEmpty)
          const AppEmptyState(
            title: 'No events in this period',
            message: 'Tasks with dates, scheduled activities and calendar blocks will appear here.',
            icon: Icons.event_available_outlined,
          ),
        if (selection.view == CalendarView.month)
          CalendarMonthView(
            page: page,
            onDay: (date) => model.select(date, CalendarView.day),
          )
        else
          CalendarAgenda(
            days: page.days,
            timeZone: page.timeZone,
            mode: page.mode,
          ),
      ],
    );
  }
}
