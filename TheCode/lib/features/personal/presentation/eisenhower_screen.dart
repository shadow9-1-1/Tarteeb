import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/lazy_sections.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/dashboard/application/dashboard_view_model.dart';
import '../../shared/planning/application/planning_providers.dart';
import '../../shared/tasks/application/task_providers.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/domain/task_order.dart';
import '../../shared/tasks/presentation/task_completion_control.dart';
import '../../shared/tasks/presentation/task_feedback_banner.dart';
import '../../shared/tasks/presentation/task_navigation.dart';
import '../../shared/tasks/presentation/task_order_screen.dart';
import '../application/eisenhower_provider.dart';
import '../domain/eisenhower_matrix.dart';

const _mode = TaskMode.personal;

extension on Quadrant {
  String get title => switch (this) {
    Quadrant.doNow => 'Do now',
    Quadrant.schedule => 'Schedule',
    Quadrant.delegate => 'Delegate',
    Quadrant.reconsider => 'Reconsider',
  };

  String get axes => switch (this) {
    Quadrant.doNow => 'Urgent and important',
    Quadrant.schedule => 'Important, less urgent',
    Quadrant.delegate => 'Urgent, less important',
    Quadrant.reconsider => 'Neither urgent nor important',
  };

  (Color, Color) colors(ColorScheme c) => switch (this) {
    Quadrant.doNow => (c.errorContainer, c.onErrorContainer),
    Quadrant.schedule => (c.primaryContainer, c.onPrimaryContainer),
    Quadrant.delegate => (c.tertiaryContainer, c.onTertiaryContainer),
    Quadrant.reconsider => (c.surfaceContainerHighest, c.onSurface),
  };
}

class EisenhowerPreview extends ConsumerWidget {
  const EisenhowerPreview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(eisenhowerProvider(true));
    final matrix = state.asData?.value;
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        onTap: () => context.push('/personal/eisenhower'),
        leading: const Icon(Icons.grid_view_rounded),
        title: Text(context.tr('Eisenhower matrix')),
        subtitle: Text(
          matrix == null
              ? context.tr(
                  state.hasError
                      ? 'Open the matrix to retry.'
                      : 'Checking open tasks…',
                )
              : matrix.total == 0
              ? context.tr('No open tasks')
              : Quadrant.values
                    .map(
                      (q) => context.tr('{0} · {1}', [
                        context.tr(q.title),
                        matrix[q].length,
                      ]),
                    )
                    .join('   '),
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}

class EisenhowerScreen extends ConsumerStatefulWidget {
  const EisenhowerScreen({super.key});
  @override
  ConsumerState<EisenhowerScreen> createState() => _EisenhowerScreenState();
}

class _EisenhowerScreenState extends ConsumerState<EisenhowerScreen> {
  Quadrant? selected;

  void _refresh() {
    ref.invalidate(tasksProvider(_mode));
    ref.invalidate(profileProvider);
    if (ref.read(liveDashboardEnabledProvider)) refreshDashboard(ref, _mode);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(eisenhowerProvider(false));
    final text = Theme.of(context).textTheme;
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  context.tr('Eisenhower matrix'),
                  style: text.headlineSmall,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                context.tr(
                  'Tasks due today or overdue are urgent. High priority means important. Open a task to edit its due date or priority.',
                ),
              ),
              Wrap(
                spacing: 12,
                children: [
                  TextButton.icon(
                    onPressed: state.isLoading ? null : _refresh,
                    icon: const Icon(Icons.refresh),
                    label: Text(context.tr('Refresh')),
                  ),
                  TextButton.icon(
                    onPressed: () => context.go(TaskNavigation.list(_mode)),
                    icon: const Icon(Icons.checklist),
                    label: Text(context.tr('All tasks')),
                  ),
                ],
              ),
              const TaskFeedbackBanner(mode: _mode),
            ],
          ),
        ),
        RepositoryStateView(
          state: state,
          sliver: true,
          loadingLabel: context.tr('Loading tasks'),
          errorMessage: context.tr(
            'Tasks could not be loaded. Please try again.',
          ),
          onRetry: _refresh,
          retryLabel: context.tr('Retry'),
          builder: (matrix) => SliverMainAxisGroup(
            slivers: [
              sectionBox(
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      context.tr('{0} open {1} · {2} · {3}', [
                        matrix.total,
                        context.tr(matrix.total == 1 ? 'task' : 'tasks'),
                        context.displayDate(matrix.today),
                        matrix.timeZone,
                      ]),
                      style: text.labelLarge,
                    ),
                    const SizedBox(height: 12),
                    _Grid(
                      matrix,
                      selected,
                      (q) =>
                          setState(() => selected = q == selected ? null : q),
                    ),
                    if (selected != null)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          icon: const Icon(Icons.clear),
                          label: Text(context.tr('Show all quadrants')),
                          onPressed: () => setState(() => selected = null),
                        ),
                      ),
                  ],
                ),
              ),
              if (matrix.total == 0)
                sectionBox(
                  AppEmptyState(
                    title: context.tr('No open tasks'),
                    message: context.tr(
                      'Add a Personal task or reopen a completed one to see it here.',
                    ),
                    actionLabel: context.tr('New task'),
                    onAction: () => context.go(TaskNavigation.create(_mode)),
                  ),
                )
              else
                for (final q in Quadrant.values)
                  if (selected == q ||
                      (selected == null && matrix[q].isNotEmpty)) ...[
                    sectionBox(
                      Padding(
                        padding: const EdgeInsetsDirectional.only(
                          top: 16,
                          bottom: 6,
                        ),
                        child: Semantics(
                          header: true,
                          child: Text(
                            context.tr('{0} · {1}', [
                              context.tr(q.title),
                              matrix[q].length,
                            ]),
                            style: text.titleMedium,
                          ),
                        ),
                      ),
                    ),
                    if (matrix[q].isEmpty)
                      sectionBox(
                        Text(context.tr('No open tasks in this quadrant.')),
                      ),
                    LazySectionRows(
                      count: matrix[q].length,
                      builder: (_, i) => _TaskRow(matrix[q][i]),
                    ),
                  ],
            ],
          ),
        ),
      ],
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid(this.matrix, this.selected, this.onSelect);
  final EisenhowerMatrix matrix;
  final Quadrant? selected;
  final ValueChanged<Quadrant> onSelect;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final theme = Theme.of(context);
      final columns =
          box.maxWidth >= MediaQuery.textScalerOf(context).scale(260) ? 2 : 1;
      Widget tile(Quadrant q) {
        final (background, foreground) = q.colors(theme.colorScheme);
        final active = q == selected;
        final shape = RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: active
              ? BorderSide(color: foreground, width: 2)
              : BorderSide.none,
        );
        return Padding(
          padding: const EdgeInsets.all(4),
          child: Semantics(
            selected: active,
            button: true,
            child: Material(
              shape: shape,
              color: background,
              child: InkWell(
                key: ValueKey('quadrant-${q.name}'),
                customBorder: shape,
                onTap: () => onSelect(q),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              context.tr('{0}', [matrix[q].length]),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                color: foreground,
                              ),
                            ),
                          ),
                          if (active)
                            Icon(
                              Icons.check_circle,
                              color: foreground,
                              size: 20,
                            ),
                        ],
                      ),
                      Text(
                        context.tr(q.title),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: foreground,
                        ),
                      ),
                      Text(
                        context.tr(q.axes),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: foreground,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }

      return Table(
        defaultVerticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
        children: [
          for (var i = 0; i < Quadrant.values.length; i += columns)
            TableRow(
              children: Quadrant.values
                  .skip(i)
                  .take(columns)
                  .map(tile)
                  .toList(),
            ),
        ],
      );
    },
  );
}

class _TaskRow extends StatelessWidget {
  const _TaskRow(this.row);
  final RankedTask row;

  @override
  Widget build(BuildContext context) {
    final task = row.task;
    return Card(
      key: ValueKey('matrix-task-${task.id}'),
      child: Column(
        children: [
          ListTile(
            leading: TaskCompletionControl(task: task, compact: true),
            title: Text(task.title),
            subtitle: Text(
              context.tr('{0} · {1} priority', [
                rankedTaskDeadline(context, row),
                context.tr(task.priority.label),
              ]),
            ),
            onTap: () => context.push(TaskNavigation.detail(_mode, task.id)),
          ),
          TaskStatusFeedback(task: task),
        ],
      ),
    );
  }
}
