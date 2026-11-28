import 'package:flutter/material.dart';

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
            Icon(icon, color: theme.colorScheme.primary, size: 28),
            const SizedBox(height: AppSpacing.md),
            Semantics(
              header: true,
              child: Text(title, style: theme.textTheme.titleLarge),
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
    title: 'Daily progress',
    icon: Icons.donut_large_outlined,
    highlight: true,
    children: [
      Text(
        '${(progress * 100).round()}%',
        style: Theme.of(context).textTheme.displaySmall,
      ),
      const SizedBox(height: AppSpacing.sm),
      Text('$completed of $total tasks complete'),
      const SizedBox(height: AppSpacing.md),
      LinearProgressIndicator(
        value: progress,
        minHeight: 8,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        semanticsLabel:
            'Daily task progress: $completed of $total tasks complete',
      ),
      const SizedBox(height: AppSpacing.md),
      Text(
        total == 0
            ? 'A little space to plan your day.'
            : completed == total
            ? 'All done. Make time to recharge.'
            : '${total - completed} tasks left. One small step at a time.',
      ),
      const SizedBox(height: AppSpacing.sm),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          onPressed: onTasks,
          child: const Text('View all tasks'),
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
    title: 'Focus time',
    icon: Icons.timer_outlined,
    children: [
      Text(
        '${data.focusMinutes} min',
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      Text('of ${data.focusGoalMinutes} min daily goal'),
      const SizedBox(height: AppSpacing.md),
      LinearProgressIndicator(
        value: data.focusProgress,
        minHeight: 8,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        semanticsLabel: 'Daily focus progress',
      ),
      const SizedBox(height: AppSpacing.md),
      const Text('Give one thing your full attention. Leave room for a break.'),
      const SizedBox(height: AppSpacing.sm),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          onPressed: onPlanner,
          child: const Text('See focus plan'),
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
    title: 'Small habits',
    icon: Icons.spa_outlined,
    children: [
      Text('${data.completedHabits} of ${data.habits.length} habits complete'),
      if (data.habits.isEmpty)
        const Padding(
          padding: EdgeInsets.only(top: AppSpacing.md),
          child: Text('Your daily habits will appear here.'),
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
                semanticLabel: habit.isCompleted ? 'Completed' : 'In progress',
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
                      '${habit.streakDays}-day streak',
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
