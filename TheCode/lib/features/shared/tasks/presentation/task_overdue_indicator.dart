import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../application/task_deadline_provider.dart';
import '../domain/task.dart';

class TaskOverdueIndicator extends ConsumerWidget {
  const TaskOverdueIndicator({required this.task, super.key});
  final Task task;
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(taskOverdueProvider(task))
      ? Semantics(
          liveRegion: true,
          child: Text(
            context.tr("Overdue"),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        )
      : const SizedBox.shrink();
}
