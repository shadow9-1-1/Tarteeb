import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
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
          Text(
            context.tr(context.feedback(progress.label)),
            style: theme.textTheme.titleMedium,
          ),
          Text(
            preview
                ? context.tr(
                    "Saving will leave this goal open without progress.",
                  )
                : context.tr("Add a milestone to track progress."),
          ),
        ],
      );
    }

    final percent = '${progress.percent}%';
    return Semantics(
      container: true,
      excludeSemantics: true,
      liveRegion: true,
      label: preview
          ? context.tr("Progress after saving")
          : context.tr("Goal progress"),
      value: '$percent · ${context.feedback(progress.label)}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (preview) Text(context.tr("Progress after saving")),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            children: [
              Text(
                context.tr(context.feedback(progress.label)),
                style: theme.textTheme.titleMedium,
              ),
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
