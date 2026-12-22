import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/lazy_sections.dart';
import '../../../core/widgets/app_empty_state.dart';
import '../../../core/widgets/repository_state_view.dart';
import '../../shared/summary/domain/productivity_summary.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../application/personal_summary_providers.dart';
import '../domain/habit_performance.dart';

class PersonalSummaryPreview extends ConsumerWidget {
  const PersonalSummaryPreview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final report = ref.watch(recentPersonalSummaryProvider);
    final summary = report.asData?.value;
    final habits = summary == null
        ? null
        : ref.watch(habitPerformanceProvider(summary));
    final performance = habits?.asData?.value;
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.secondaryContainer,
      margin: const EdgeInsets.only(bottom: 16),
      child: InkWell(
        onTap: () => context.push(
          summary?.range.location(TaskMode.personal) ?? '/personal/summary',
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.insights_outlined),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Last 7 days',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const SizedBox(height: 8),
              if (summary == null)
                Text(
                  report.isLoading
                      ? 'Loading summary…'
                      : 'Open Personal summary',
                )
              else ...[
                Wrap(
                  spacing: 24,
                  runSpacing: 12,
                  children: [
                    _value(
                      context,
                      'Tasks completed',
                      '${summary.completedTasks.length}',
                    ),
                    _value(context, 'Focus time', summary.focusTimeLabel),
                    _value(
                      context,
                      'Habit check-ins',
                      performance == null
                          ? habits!.hasError
                                ? 'Unavailable'
                                : 'Loading…'
                          : performance.scheduled == 0
                          ? 'None scheduled'
                          : '${performance.completed} of ${performance.scheduled}',
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text('View summary', style: theme.textTheme.labelLarge),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _value(BuildContext context, String label, String value) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(value, style: Theme.of(context).textTheme.titleLarge),
      Text(label),
    ],
  );
}

class HabitPerformanceSection extends ConsumerWidget {
  const HabitPerformanceSection(this.summary, {super.key});
  final ProductivitySummary summary;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SliverMainAxisGroup(
    slivers: [
      sectionBox(
        Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 8),
          child: Text(
            'Habit performance',
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      ),
      RepositoryStateView(
        state: ref.watch(habitPerformanceProvider(summary)),
        sliver: true,
        loadingLabel: 'Loading habit history',
        errorMessage: 'Habit performance could not be loaded.',
        retryLabel: 'Retry habit history',
        onRetry: () => refreshHabitPerformance(ref),
        builder: (result) => _results(context, result),
      ),
    ],
  );

  Widget _results(BuildContext context, HabitPerformance result) {
    if (result.scheduled == 0) {
      return sectionBox(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (summary.isEmpty)
              const AppEmptyState(
                title: 'No activity in this range',
                message: 'Choose different dates or record a task, focus session or habit check-in.',
              ),
            Text(
              summary.habits.isEmpty
                  ? 'No active habits yet.'
                  : 'No habit days scheduled in this range through today.',
            ),
            TextButton(
              onPressed: () => context.push('/personal/habits'),
              child: const Text('Manage habits'),
            ),
          ],
        ),
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        sectionBox(
          Card(
            color: Theme.of(context).colorScheme.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${result.percent}% of scheduled habit days complete',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: result.completed / result.scheduled,
                  ),
                  const SizedBox(height: 8),
                  Text('${result.completed} of ${result.scheduled} check-ins'),
                  const SizedBox(height: 8),
                  const Text(
                    'Each active habit uses its current schedule and local dates through today.',
                  ),
                ],
              ),
            ),
          ),
        ),
        LazySectionRows(
          count: result.rows.length,
          builder: (context, index) {
            final row = result.rows[index];
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      row.habit.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      '${row.completed} of ${row.scheduled} days · ${(100 * row.fraction).round()}%',
                    ),
                    Text(
                      row.habit.timeZone,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(value: row.fraction),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
