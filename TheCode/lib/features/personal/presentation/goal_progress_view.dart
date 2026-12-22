import 'package:flutter/material.dart';

import '../../../core/theme/app_tokens.dart';
import '../domain/personal_goal.dart';

class GoalProgressView extends StatelessWidget {
  const GoalProgressView(this.progress, {this.preview = false, super.key});

  final GoalProgress progress;
  final bool preview;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fraction = progress.fraction;
    if (fraction == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(progress.label, style: theme.textTheme.titleMedium),
          Text(
            preview
                ? 'Saving will leave this goal open without progress.'
                : 'Add a milestone to track progress.',
          ),
        ],
      );
    }

    final percent = '${progress.percent}%';
    return Semantics(
      container: true,
      excludeSemantics: true,
      liveRegion: true,
      label: preview ? 'Progress after saving' : 'Goal progress',
      value: '$percent · ${progress.label}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (preview) const Text('Progress after saving'),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            children: [
              Text(progress.label, style: theme.textTheme.titleMedium),
              Text(
                percent,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          LinearProgressIndicator(
            value: fraction,
            minHeight: 8,
            borderRadius: BorderRadius.circular(AppRadius.sm),
          ),
        ],
      ),
    );
  }
}
