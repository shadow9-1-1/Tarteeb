import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/lazy_sections.dart';
import '../../../../core/widgets/repository_state_view.dart';
import '../../dashboard/application/dashboard_view_model.dart';
import '../../planning/application/planning_providers.dart';
import '../application/task_order_provider.dart';
import '../application/task_providers.dart';
import '../domain/task_mode.dart';
import '../domain/task_order.dart';
import 'task_navigation.dart';

String _title(BuildContext context, TaskMode mode) => mode == TaskMode.personal
    ? context.tr("Suggested order")
    : context.tr("Task order");

String rankedTaskDeadline(BuildContext context, RankedTask row) {
  final deadline = row.localDeadline;
  final time = deadline == null
      ? ''
      : context.tr(" at {0}", [deadline.toIso8601String().substring(11, 16)]);
  return switch (row.urgency) {
    TaskUrgency.overdue => context.tr("Overdue · {0}{1}", [
      context.displayDate(row.day),
      time,
    ]),
    TaskUrgency.today => context.tr("Due today{0}", [time]),
    TaskUrgency.later => context.tr("Due {0}{1}", [
      context.displayDate(row.day),
      time,
    ]),
    TaskUrgency.undated => context.tr("No due date"),
  };
}

String _factors(BuildContext context, RankedTask row) {
  final minutes = row.task.estimatedMinutes;
  return context.tr("{0} priority · {1}", [
    context.tr(row.task.priority.label),
    minutes == null
        ? context.tr('No estimate')
        : context.tr('{0} min', [minutes]),
  ]);
}

class TaskOrderButton extends StatelessWidget {
  const TaskOrderButton({required this.mode, super.key});
  final TaskMode mode;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => context.push(TaskNavigation.order(mode)),
    icon: const Icon(Icons.format_list_numbered),
    label: Text(_title(context, mode)),
  );
}

class SuggestedOrderPreview extends ConsumerWidget {
  const SuggestedOrderPreview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const mode = TaskMode.personal;
    final state = ref.watch(taskOrderProvider((mode: mode, dashboard: true)));
    final first = state.asData?.value.rows.firstOrNull;
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: () => context.push(TaskNavigation.order(mode)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.format_list_numbered,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _title(context, mode),
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 8),
              if (first != null) ...[
                Text(
                  context.tr("First up · {0}", [first.task.title]),
                  style: theme.textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  '${rankedTaskDeadline(context, first)} · ${_factors(context, first)}',
                ),
              ] else
                Text(
                  state.isLoading
                      ? context.tr("Checking open tasks…")
                      : state.hasError
                      ? context.tr("Open suggestions to retry.")
                      : context.tr("No open tasks to rank."),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class TaskOrderScreen extends ConsumerStatefulWidget {
  const TaskOrderScreen({required this.mode, super.key});
  final TaskMode mode;
  @override
  ConsumerState<TaskOrderScreen> createState() => _TaskOrderScreenState();
}

class _TaskOrderScreenState extends ConsumerState<TaskOrderScreen>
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

  void _refresh() {
    ref.invalidate(tasksProvider(widget.mode));
    ref.invalidate(profileProvider);
    if (ref.read(liveDashboardEnabledProvider)) {
      refreshDashboard(ref, widget.mode);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mode = widget.mode;
    final order = ref.watch(taskOrderProvider((mode: mode, dashboard: false)));
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  _title(context, mode),
                  style: theme.textTheme.headlineSmall,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                mode == TaskMode.campus
                    ? context.tr(
                        "Review open Campus tasks and assignments. Open a task to edit its deadline, priority or estimated effort.",
                      )
                    : context.tr(
                        "Open a task to review it or edit its priority, due date and effort. Your schedule stays unchanged.",
                      ),
              ),
              Wrap(
                spacing: 12,
                children: [
                  TextButton.icon(
                    onPressed: order.isLoading ? null : _refresh,
                    icon: const Icon(Icons.refresh),
                    label: Text(context.tr("Refresh order")),
                  ),
                  TextButton.icon(
                    onPressed: () => context.go(TaskNavigation.list(mode)),
                    icon: const Icon(Icons.checklist),
                    label: Text(context.tr("All tasks")),
                  ),
                ],
              ),
              ExpansionTile(
                title: Text(context.tr("How tasks are ranked")),
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 12),
                children: [
                  Text(
                    context.tr(
                      "Overdue tasks come first, then tasks due today, later and those without a deadline. Within each group, higher priority wins, then earlier deadlines, then shorter estimates. Untimed deadlines come after timed ones on the same date. Missing estimates come last in a tie. Task ID breaks any remaining ties.",
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
        RepositoryStateView(
          sliver: true,
          state: order,
          loadingLabel: context.tr("Ordering your tasks"),
          errorMessage: context.tr("Could not load suggestions."),
          onRetry: _refresh,
          isEmpty: (value) => value.rows.isEmpty,
          empty: AppEmptyState(
            title: context.tr("No open tasks"),
            message: context.tr(
              "Create a {0} task or reopen a completed one to see suggestions.",
              [context.tr(TaskNavigation.label(mode))],
            ),
            actionLabel: context.tr("New task"),
            onAction: () => context.go(TaskNavigation.create(mode)),
          ),
          builder: (value) => SliverMainAxisGroup(
            slivers: [
              sectionBox(
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    context.tr("{0} open {1} · {2} · {3}", [
                      value.rows.length,
                      context.tr(value.rows.length == 1 ? 'task' : 'tasks'),
                      context.displayDate(value.today),
                      value.timeZone,
                    ]),
                    style: theme.textTheme.labelLarge,
                  ),
                ),
              ),
              LazySectionRows(
                count: value.rows.length,
                builder: (context, index) =>
                    _SuggestionCard(value.rows[index], index + 1),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SuggestionCard extends StatelessWidget {
  const _SuggestionCard(this.row, this.position);
  final RankedTask row;
  final int position;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      key: ValueKey('suggestion-${row.task.id}'),
      color: position == 1 ? colors.primaryContainer : null,
      child: InkWell(
        onTap: () =>
            context.push(TaskNavigation.detail(row.task.mode, row.task.id)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '$position. ${row.task.title}',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                rankedTaskDeadline(context, row),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: row.urgency == TaskUrgency.overdue
                      ? colors.error
                      : null,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(_factors(context, row)),
            ],
          ),
        ),
      ),
    );
  }
}
