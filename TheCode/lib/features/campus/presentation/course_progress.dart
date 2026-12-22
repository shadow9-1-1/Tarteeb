import 'package:flutter/material.dart';

import '../../../core/l10n/app_strings.dart';
import '../domain/course_metrics.dart';

class CourseProgress extends StatelessWidget {
  const CourseProgress({required this.metrics, super.key});
  final CourseMetrics metrics;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final completion = metrics.completion;
    final runs = metrics.focusRuns;
    final seconds = metrics.studySeconds % 60;
    final percent = switch (completion) {
      null => '',
      > 0 && < 0.01 => '<1%',
      > 0.99 && < 1 => '>99%',
      _ => '${(completion * 100).round()}%',
    };
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                context.tr("Course progress"),
                style: theme.textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 16),
            Text(context.tr("Study time"), style: theme.textTheme.labelLarge),
            Text(
              context.tr("{0} min{1}", [
                metrics.studyMinutes,
                seconds == 0 ? '' : context.tr(' {0} sec', [seconds]),
              ]),
              style: theme.textTheme.headlineMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            Text(
              runs == 0
                  ? context.tr("No focus sessions recorded yet.")
                  : context.tr("{0} saved focus {1}", [
                      runs,
                      context.tr(runs == 1 ? 'session' : 'sessions'),
                    ]),
            ),
            const Divider(height: 32),
            Text(
              context.tr("Assignment completion"),
              style: theme.textTheme.labelLarge,
            ),
            if (completion == null)
              Text(context.tr("No assignments to measure yet."))
            else ...[
              const SizedBox(height: 6),
              Text(
                context.tr("{0} of {1} completed · {2}", [
                  metrics.completed,
                  metrics.total,
                  percent,
                ]),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: completion,
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
                semanticsLabel: context.tr("Assignment completion"),
              ),
              const SizedBox(height: 6),
              Text(
                metrics.remaining == 0
                    ? context.tr("All assignments complete")
                    : context.tr("{0} remaining", [metrics.remaining]),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
