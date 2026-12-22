import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../../../../core/widgets/app_loader.dart';
import '../../../../core/widgets/repository_error.dart';
import '../application/task_status_view_model.dart';
import '../application/task_feedback_view_model.dart';
import '../domain/task.dart';
import 'task_schedule_check.dart';

Future<void> changeTaskStatus(
  BuildContext context,
  WidgetRef ref,
  Task task,
  TaskStatus status,
) async {
  ref.read(taskFeedbackProvider(task.mode).notifier).clear();
  final check = scheduleCheckFor(ref, task.mode);
  final start = task.startsAt, end = task.endsAt;
  final saved = await ref
      .read(taskStatusViewModelProvider((task.mode, task.id)).notifier)
      .setStatus(
        task,
        status,
        confirmReopen: check == null || start == null || end == null
            ? null
            : () => check(context, ref, task.id, task.title, start, end),
      );
  if (saved == null || !context.mounted) return;
  ref
      .read(taskFeedbackProvider(task.mode).notifier)
      .show(
        status == TaskStatus.toDo && task.isCompleted
            ? 'Task reopened.'
            : 'Task marked ${status.label.toLowerCase()}.',
      );
}

/// Explicit complete/reopen commands. Reopening returns to pending (To do).
class TaskCompletionControl extends ConsumerWidget {
  const TaskCompletionControl({
    required this.task,
    this.compact = false,
    this.enabled = true,
    super.key,
  });
  final Task task;
  final bool compact, enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref
        .watch(taskStatusViewModelProvider((task.mode, task.id)))
        .isLoading;
    final label = task.isCompleted
        ? context.tr("Reopen task")
        : context.tr("Mark complete");
    final target = task.isCompleted ? TaskStatus.toDo : TaskStatus.completed;
    void change() => changeTaskStatus(context, ref, task, target);
    if (compact) {
      return Checkbox(
        value: task.isCompleted,
        semanticLabel: context.tr('{0}: {1}', [label, task.title]),
        onChanged: !enabled || pending ? null : (_) => change(),
      );
    }
    return AppButton(
      label: label,
      icon: task.isCompleted ? Icons.replay : Icons.check_circle_outline,
      variant: AppButtonVariant.secondary,
      onPressed: !enabled || pending ? null : change,
    );
  }
}

class TaskStatusFeedback extends ConsumerWidget {
  const TaskStatusFeedback({required this.task, super.key});
  final Task task;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(taskStatusViewModelProvider((task.mode, task.id)));
    if (state.isLoading) return AppLoader(label: context.tr("Updating status"));
    if (state.hasError) {
      return AppErrorBanner(
        message: repositoryWriteMessage(
          state.error!,
          context.tr("Status could not be updated. Please try again."),
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
