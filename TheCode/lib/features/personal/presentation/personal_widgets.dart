import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../../../core/theme/app_tokens.dart';
import '../domain/personal_data.dart';

class PersonalCard extends StatelessWidget {
  const PersonalCard({
    required this.title,
    required this.icon,
    required this.children,
    this.highlight = false,
    super.key,
  });
  final String title;
  final IconData icon;
  final List<Widget> children;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: highlight ? theme.colorScheme.primaryContainer : null,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, color: theme.colorScheme.primary, size: 24),
                const SizedBox(width: 10),
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(title, style: theme.textTheme.titleLarge),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            ...children,
          ],
        ),
      ),
    );
  }
}

class PersonalProgressCard extends StatelessWidget {
  const PersonalProgressCard({
    required this.completed,
    required this.total,
    required this.progress,
    required this.onTasks,
    super.key,
  });
  final int completed, total;
  final double progress;
  final VoidCallback onTasks;

  @override
  Widget build(BuildContext context) => PersonalCard(
    title: context.tr("Daily progress"),
    icon: Icons.donut_large_outlined,
    highlight: true,
    children: [
      Text(
        '${(progress * 100).round()}%',
        style: Theme.of(context).textTheme.displaySmall,
      ),
      const SizedBox(height: AppSpacing.sm),
      Text(context.tr("{0} of {1} tasks complete", [completed, total])),
      const SizedBox(height: AppSpacing.md),
      LinearProgressIndicator(
        value: progress,
        minHeight: 8,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        semanticsLabel: context.tr(
          "Daily task progress: {0} of {1} tasks complete",
          [completed, total],
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      Text(
        total == 0
            ? context.tr("A little space to plan your day.")
            : completed == total
            ? context.tr("All done. Make time to recharge.")
            : context.tr("{0} tasks left. One small step at a time.", [
                total - completed,
              ]),
      ),
      const SizedBox(height: AppSpacing.sm),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          onPressed: onTasks,
          child: Text(context.tr("View all tasks")),
        ),
      ),
    ],
  );
}

class PersonalFocusCard extends StatelessWidget {
  const PersonalFocusCard({
    required this.data,
    required this.onPlanner,
    super.key,
  });
  final PersonalData data;
  final VoidCallback onPlanner;

  @override
  Widget build(BuildContext context) => PersonalCard(
    title: context.tr("Focus time"),
    icon: Icons.timer_outlined,
    children: [
      Text(
        context.tr("{0} min", [data.focusMinutes]),
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      Text(context.tr("of {0} min daily goal", [data.focusGoalMinutes])),
      const SizedBox(height: AppSpacing.md),
      LinearProgressIndicator(
        value: data.focusProgress,
        minHeight: 8,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        semanticsLabel: context.tr("Daily focus progress"),
      ),
      const SizedBox(height: AppSpacing.md),
      Text(
        context.tr(
          "Give one thing your full attention. Leave room for a break.",
        ),
      ),
      const SizedBox(height: AppSpacing.sm),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          onPressed: onPlanner,
          child: Text(context.tr("See focus plan")),
        ),
      ),
    ],
  );
}

class PersonalHabitsCard extends StatelessWidget {
  const PersonalHabitsCard({required this.data, super.key});
  final PersonalData data;

  @override
  Widget build(BuildContext context) => PersonalCard(
    title: context.tr("Small habits"),
    icon: Icons.spa_outlined,
    children: [
      Text(
        context.tr("{0} of {1} habits complete", [
          data.completedHabits,
          data.habits.length,
        ]),
      ),
      if (data.habits.isEmpty)
        Padding(
          padding: EdgeInsets.only(top: AppSpacing.md),
          child: Text(context.tr("Your daily habits will appear here.")),
        ),
      for (final habit in data.habits)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                habit.isCompleted ? Icons.check_circle : Icons.circle_outlined,
                color: Theme.of(context).colorScheme.primary,
                semanticLabel: habit.isCompleted
                    ? context.tr("Completed")
                    : context.tr("In progress"),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      habit.title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(habit.detail),
                    Text(
                      context.tr("{0}-day streak", [habit.streakDays]),
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

class PersonalPlanCard extends StatelessWidget {
  const PersonalPlanCard({required this.block, super.key});
  final PersonalPlanBlock block;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: PersonalCard(
      title: block.title,
      icon: Icons.schedule,
      children: [
        Text(block.time, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        Text(block.detail),
      ],
    ),
  );
}
