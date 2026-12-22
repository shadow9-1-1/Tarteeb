import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/state/app_clock.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/calendar/domain/calendar.dart';
import '../../shared/calendar/presentation/calendar_views.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/personal_planner_provider.dart';
import '../application/time_block_providers.dart';
import '../domain/personal_planner.dart';
import 'personal_conflicts.dart';
import 'planner_schedule_dialog.dart';

class PersonalTaskPlannerScreen extends ConsumerStatefulWidget {
  const PersonalTaskPlannerScreen({super.key});
  @override
  ConsumerState<PersonalTaskPlannerScreen> createState() => _PlannerState();
}

class _PlannerState extends ConsumerState<PersonalTaskPlannerScreen>
    with WidgetsBindingObserver {
  String? _message;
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

  void _refresh() {
    ref.invalidate(tasksProvider(TaskMode.personal));
    ref.invalidate(personalEventsProvider);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _arrange(Task task, PersonalPlan plan) async {
    final repository = ref.read(taskRepositoryProvider);
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => PlannerScheduleDialog(
        task: task,
        date: plan.selection.date,
        zone: plan.timeZone,
      ),
    );
    if (mounted &&
        identical(repository, ref.read(taskRepositoryProvider)) &&
        saved == true) {
      setState(
        () => _message = context.tr(
          "Plan saved. Tasks appear on their scheduled dates.",
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(taskRepositoryProvider, (_, _) {
      if (mounted) setState(() => _message = null);
    });
    return SliverToBoxAdapter(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1000),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => context.go('/personal'),
                    icon: const Icon(Icons.arrow_back),
                    label: Text(context.tr("Personal dashboard")),
                  ),
                ),
                Semantics(
                  header: true,
                  child: Text(
                    context.tr("Personal planner"),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                Text(
                  context.tr("Schedule a task or add a time block on its own."),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh),
                      label: Text(context.tr("Refresh planner")),
                    ),
                    TextButton(
                      onPressed: () => context.go('/personal/tasks/new'),
                      child: Text(context.tr("Add task")),
                    ),
                    TextButton(
                      onPressed: () => context.go('/personal/tasks'),
                      child: Text(context.tr("All Personal tasks")),
                    ),
                  ],
                ),
                if (_message != null)
                  Semantics(liveRegion: true, child: Text(_message!)),
                RepositoryStateView(
                  state: ref.watch(personalPlanProvider),
                  loadingLabel: context.tr("Loading your plan"),
                  errorMessage: context.tr(
                    "Your plan could not be loaded. Please try again.",
                  ),
                  retryLabel: context.tr("Retry planner"),
                  onRetry: _refresh,
                  builder: (plan) => _content(plan),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _content(PersonalPlan plan) {
    final selection = plan.selection;
    final model = ref.read(personalPlannerSelectionProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(context.tr("Time zone: {0}", [plan.timeZone])),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            AddTimeBlockButton(
              date: selection.date,
              zone: plan.timeZone,
              onCreated: (date) => model.select(date, selection.view),
            ),
            for (final view in [CalendarView.day, CalendarView.week])
              ChoiceChip(
                label: Text(
                  view == CalendarView.day
                      ? context.tr("Day")
                      : context.tr("Week"),
                ),
                selected: selection.view == view,
                onSelected: (_) => model.select(selection.date, view),
              ),
          ],
        ),
        Semantics(
          header: true,
          liveRegion: true,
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
              tooltip: context.tr("Previous {0}", [
                context.tr(selection.view.name),
              ]),
              onPressed: selection.move(-1) == null
                  ? null
                  : () {
                      model.select(selection.move(-1)!.date, selection.view);
                    },
              icon: const Icon(Icons.chevron_left),
            ),
            TextButton(
              onPressed: () => model.select(
                CalendarCalculator.local(
                  ref.read(appClockProvider)(),
                  plan.timeZone,
                ),
                selection.view,
              ),
              child: Text(context.tr("Today")),
            ),
            TextButton(
              onPressed: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: selection.date,
                  firstDate: DateTime(1),
                  lastDate: DateTime(9999, 12, 31),
                  helpText: context.tr("Go to planner date"),
                );
                if (date != null && mounted) model.select(date, selection.view);
              },
              child: Text(context.tr("Go to date")),
            ),
            IconButton(
              tooltip: context.tr("Next {0}", [
                context.tr(selection.view.name),
              ]),
              onPressed: selection.move(1) == null
                  ? null
                  : () {
                      model.select(selection.move(1)!.date, selection.view);
                    },
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        Text(
          context.tr(
            "{0} scheduled tasks · {1} unplanned tasks · {2} time {3}",
            [
              plan.scheduledCount,
              plan.unplanned.length,
              plan.blockCount,
              context.tr(plan.blockCount == 1 ? 'block' : 'blocks'),
            ],
          ),
        ),
        for (final day in plan.days) ...[
          const SizedBox(height: 20),
          Semantics(
            header: true,
            child: Text(
              MaterialLocalizations.of(context).formatFullDate(day.date),
              key: ValueKey(
                'planner-day-${day.date.toIso8601String().substring(0, 10)}',
              ),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          PersonalConflictPanel(conflicts: day.conflicts, zone: plan.timeZone),
          if (day.entries.isEmpty) Text(context.tr("No tasks scheduled")),
          for (final entry in day.entries)
            switch (entry) {
              ScheduledTask(:final task) => _task(task, plan, day: day),
              PlannedBlock(:final block) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        block.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(context.tr("Time block")),
                      Text(
                        '${_at(entry.start, plan)} – ${_at(entry.end, plan)}',
                      ),
                    ],
                  ),
                ),
              ),
            },
        ],
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text(
            context.tr("Unplanned tasks"),
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
        Text(
          context.tr(
            "Open tasks without a time block. Choose Schedule to place one on any day.",
          ),
        ),
        if (plan.unplanned.isEmpty)
          Text(context.tr("No unplanned tasks. Add a task to get started.")),
        for (final task in plan.unplanned) _task(task, plan),
      ],
    );
  }

  String _at(DateTime value, PersonalPlan plan) => CalendarCalculator.local(
    value,
    plan.timeZone,
  ).toIso8601String().substring(0, 16).replaceFirst('T', ' ');

  Widget _task(Task task, PersonalPlan plan, {PlannerDay? day}) {
    return Card(
      key: ValueKey(
        'planner-task-${task.id}-${day?.date.toIso8601String() ?? 'unplanned'}',
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(task.title, style: Theme.of(context).textTheme.titleMedium),
            Text(context.tr(task.status.label)),
            if (task.startsAt != null)
              Text('${_at(task.startsAt!, plan)} – ${_at(task.endsAt!, plan)}'),
            if (task.dueDate != null)
              Text(
                context.tr("Deadline: {0}", [
                  context.displayDate(task.dueDate),
                ]),
              )
            else if (task.dueAt != null)
              Text(
                context.tr("Deadline: {0}", [
                  context.displayDate(_at(task.dueAt!, plan)),
                ]),
              ),
            if (task.checklist.items.isNotEmpty)
              Text(context.feedback(task.checklist.progressLabel)),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton(
                  onPressed: () => _arrange(task, plan),
                  child: Text(
                    day == null
                        ? context.tr("Schedule")
                        : context.tr("Reschedule"),
                  ),
                ),
                TextButton(
                  onPressed: () => context.go('/personal/tasks/${task.id}'),
                  child: Text(context.tr("View task")),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
