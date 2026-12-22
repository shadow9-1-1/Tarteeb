import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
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
                      context.tr("Last 7 days"),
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
                      ? context.tr("Loading summary…")
                      : context.tr("Open Personal summary"),
                )
              else ...[
                Wrap(
                  spacing: 24,
                  runSpacing: 12,
                  children: [
                    _value(
                      context,
                      context.tr("Tasks completed"),
                      '${summary.completedTasks.length}',
                    ),
                    _value(
                      context,
                      context.tr("Focus time"),
                      summary.focusTimeLabel,
                    ),
                    _value(
                      context,
                      context.tr("Habit check-ins"),
                      performance == null
                          ? habits!.hasError
                                ? context.tr("Unavailable")
                                : context.tr("Loading…")
                          : performance.scheduled == 0
                          ? context.tr("None scheduled")
                          : context.tr("{0} of {1}", [
                              performance.completed,
                              performance.scheduled,
                            ]),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  context.tr("View summary"),
                  style: theme.textTheme.labelLarge,
                ),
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
            context.tr("Habit performance"),
            style: Theme.of(context).textTheme.titleLarge,
          ),
        ),
      ),
      RepositoryStateView(
        state: ref.watch(habitPerformanceProvider(summary)),
        sliver: true,
        loadingLabel: context.tr("Loading habit history"),
        errorMessage: context.tr("Habit performance could not be loaded."),
        retryLabel: context.tr("Retry habit history"),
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
              AppEmptyState(
                title: context.tr("No activity in this range"),
                message: context.tr(
                  "Choose different dates or record a task, focus session or habit check-in.",
                ),
              ),
            Text(
              summary.habits.isEmpty
                  ? context.tr("No active habits yet.")
                  : context.tr(
                      "No habit days scheduled in this range through today.",
                    ),
            ),
            TextButton(
              onPressed: () => context.push('/personal/habits'),
              child: Text(context.tr("Manage habits")),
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
                    context.tr("{0}% of scheduled habit days complete", [
                      result.percent,
                    ]),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: result.completed / result.scheduled,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr("{0} of {1} check-ins", [
                      result.completed,
                      result.scheduled,
                    ]),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr(
                      "Each active habit uses its current schedule and local dates through today.",
                    ),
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
                      context.tr("{0} of {1} days · {2}%", [
                        row.completed,
                        row.scheduled,
                        (100 * row.fraction).round(),
                      ]),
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
