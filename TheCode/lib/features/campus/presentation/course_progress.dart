import 'package:flutter/material.dart';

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
              child: Text('Course progress', style: theme.textTheme.titleLarge),
            ),
            const SizedBox(height: 16),
            Text('Study time', style: theme.textTheme.labelLarge),
            Text(
              '${metrics.studyMinutes} min${seconds == 0 ? '' : ' $seconds sec'}',
              style: theme.textTheme.headlineMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            Text(
              runs == 0
                  ? 'No focus sessions recorded yet.'
                  : '$runs saved focus ${runs == 1 ? 'session' : 'sessions'}',
            ),
            const Divider(height: 32),
            Text('Assignment completion', style: theme.textTheme.labelLarge),
            if (completion == null)
              const Text('No assignments to measure yet.')
            else ...[
              const SizedBox(height: 6),
              Text(
                '${metrics.completed} of ${metrics.total} completed · $percent',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: completion,
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
                semanticsLabel: 'Assignment completion',
              ),
              const SizedBox(height: 6),
              Text(
                metrics.remaining == 0
                    ? 'All assignments complete'
                    : '${metrics.remaining} remaining',
              ),
            ],
          ],
        ),
      ),
    );
  }
}
