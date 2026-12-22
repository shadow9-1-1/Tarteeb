import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_confirmation_sheet.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/app_error_banner.dart';
import '../../../../core/widgets/repository_error.dart';
import '../../../../core/widgets/app_loader.dart';
import '../application/task_actions.dart';
import '../application/task_feedback_view_model.dart';
import '../application/task_providers.dart';
import '../application/task_status_view_model.dart';
import '../domain/task.dart';
import '../domain/task_mode.dart';
import 'task_navigation.dart';
import 'task_page.dart';
import 'task_due_date_field.dart';
import 'task_completion_control.dart';
import 'task_overdue_indicator.dart';
import '../../reminders/domain/reminder.dart';
import '../../reminders/presentation/reminder_control.dart';

class TaskDetailScreen extends ConsumerStatefulWidget {
  const TaskDetailScreen({
    required this.mode,
    required this.taskId,
    this.projectControl,
    this.noteControl,
    super.key,
  });
  final TaskMode mode;
  final String taskId;
  final Widget Function(Task task, bool enabled)? projectControl;
  final Widget Function(Task task, bool enabled)? noteControl;

  @override
  ConsumerState<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends ConsumerState<TaskDetailScreen> {
  bool _saving = false;
  bool _deleting = false;
  bool _confirming = false;
  String? _error;
  (String, bool)? _retryChecklist;

  Future<void> _setChecklist(Task task, String itemId, bool completed) async {
    if (_busy) return;
    final actions = ref.read(taskActionsProvider);
    setState(() {
      _saving = true;
      _error = null;
      _retryChecklist = (itemId, completed);
    });
    try {
      await actions.setChecklistItem(task, itemId, completed);
      if (!mounted || !identical(actions, ref.read(taskActionsProvider))) {
        return;
      }
      setState(() => _retryChecklist = null);
      ref
          .read(taskFeedbackProvider(task.mode).notifier)
          .show(task.isAssignment ? 'Subtask updated.' : 'Checklist updated.');
    } catch (error) {
      if (!mounted || !identical(actions, ref.read(taskActionsProvider))) {
        return;
      }
      setState(
        () => _error = repositoryWriteMessage(
          error,
          task.isAssignment
              ? 'Subtask could not be saved. Please try again.'
              : 'Checklist could not be saved. Please try again.',
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool get _busy =>
      _saving ||
      ref
          .read(taskStatusViewModelProvider((widget.mode, widget.taskId)))
          .isLoading;

  Future<void> _delete(Task task) async {
    if (_busy || _confirming) return;
    _confirming = true;
    final confirmed = await showAppConfirmationSheet(
      context: context,
      title: 'Delete task?',
      message: 'This task will be removed from your tasks and dashboard.',
      confirmLabel: 'Delete task',
      destructive: true,
    );
    _confirming = false;
    if (!confirmed || !mounted) return;
    ref.read(taskFeedbackProvider(task.mode).notifier).clear();
    setState(() {
      _saving = true;
      _deleting = true;
      _error = null;
    });
    try {
      await ref.read(taskActionsProvider).delete(task);
      if (!mounted) return;
      ref.read(taskFeedbackProvider(task.mode).notifier).show('Task deleted.');
      context.go(TaskNavigation.list(task.mode));
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = repositoryWriteMessage(
            error,
            'Task could not be deleted. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _deleting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(taskStatusViewModelProvider((widget.mode, widget.taskId)));
    return TaskPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: _busy
                  ? null
                  : () => context.go(TaskNavigation.list(widget.mode)),
              icon: const Icon(Icons.arrow_back),
              label: Text('Back to ${TaskNavigation.label(widget.mode)} tasks'),
            ),
          ),
          ref
              .watch(taskProvider((widget.mode, widget.taskId)))
              .when(
                skipLoadingOnRefresh: false,
                loading: () => const AppLoader(label: 'Loading task'),
                error: (error, _) => RepositoryError(
                  error: error,
                  fallback: 'Task could not be loaded. Please try again.',
                  retryLabel: 'Retry',
                  onRetry: () => ref.invalidate(tasksProvider(widget.mode)),
                ),
                data: (task) => task == null
                    ? const AppEmptyState(
                        title: 'Task not found',
                        message: 'It may belong to another mode or a previous app session.',
                      )
                    : _content(context, task),
              ),
        ],
      ),
    );
  }

  Widget _content(BuildContext context, Task task) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        '${TaskNavigation.label(task.mode)} task',
        style: Theme.of(context).textTheme.labelLarge,
      ),
      const SizedBox(height: AppSpacing.sm),
      Semantics(
        header: true,
        child: Text(
          task.title,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ),
      const SizedBox(height: AppSpacing.md),
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Chip(
          avatar: const Icon(Icons.flag_outlined, size: 18),
          label: Text('${task.priority.label} priority', maxLines: 3),
        ),
      ),
      const SizedBox(height: AppSpacing.lg),
      Text(taskDueLabel(task)),
      if (task.repeat case final rule?)
        Text(
          'Repeats ${rule.frequency.label.toLowerCase()} from ${rule.start}. Completing a date leaves future deadlines open.',
        ),
      TaskOverdueIndicator(task: task),
      if (task.mode == TaskMode.personal)
        ?widget.projectControl?.call(task, !_busy),
      if (ReminderTargets.task(task) case final target?)
        ReminderControl(
          key: ValueKey('reminder-${task.mode.name}-${task.id}'),
          source: target.source,
          dateOnly: target.date != null,
        ),
      if (task.startsAt != null && task.endsAt != null) ...[
        const SizedBox(height: AppSpacing.sm),
        Text('Starts ${task.startsAt!.toLocal().toString().substring(0, 16)}'),
        Text('Ends ${task.endsAt!.toLocal().toString().substring(0, 16)}'),
      ],
      const SizedBox(height: AppSpacing.lg),
      if (task.category != null) ...[
        Text('Category: ${task.category}'),
        const SizedBox(height: AppSpacing.sm),
      ],
      if (task.tags.isNotEmpty) ...[
        Text('Tags', style: Theme.of(context).textTheme.titleMedium),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [for (final tag in task.tags) Chip(label: Text(tag))],
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
      if (task.estimatedMinutes != null) ...[
        Text('Estimated effort: ${task.estimatedMinutes} minutes'),
        const SizedBox(height: AppSpacing.sm),
      ],
      Text('Description', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: AppSpacing.sm),
      Text(task.description.isEmpty ? 'No description yet.' : task.description),
      if (task.mode == TaskMode.personal || task.isAssignment) ...[
        if (task.mode == TaskMode.personal)
          ?widget.noteControl?.call(task, !_busy),
        const SizedBox(height: AppSpacing.lg),
        Text(
          task.isAssignment ? 'Subtasks' : 'Checklist',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (task.isAssignment) ...[
          if (task.checklist.items.isEmpty)
            const Text('Use Edit task to add subtasks.')
          else ...[
            Text(task.checklist.subtaskProgress),
            const SizedBox(height: AppSpacing.sm),
            LinearProgressIndicator(
              value: task.checklist.completed / task.checklist.items.length,
            ),
            const SizedBox(height: AppSpacing.sm),
            const Text('Assignment status is set separately.'),
          ],
        ] else
          Text(
            task.checklist.items.isEmpty
                ? 'No checklist items. Use Edit task to add steps.'
                : task.checklist.progressLabel,
          ),
        for (final item in task.checklist.items)
          CheckboxListTile(
            key: ValueKey('checklist-${item.id}'),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text(item.title),
            value: item.isCompleted,
            onChanged: _busy
                ? null
                : (completed) => _setChecklist(task, item.id, completed!),
          ),
        if (_saving && !_deleting)
          AppLoader(
            label: task.isAssignment ? 'Saving subtask' : 'Saving checklist',
          ),
        if (_error != null && _retryChecklist != null)
          TextButton(
            onPressed: _busy
                ? null
                : () => _setChecklist(
                    task,
                    _retryChecklist!.$1,
                    _retryChecklist!.$2,
                  ),
            child: Text(
              task.isAssignment ? 'Retry subtask' : 'Retry checklist',
            ),
          ),
      ],
      const SizedBox(height: AppSpacing.lg),
      Text('Status', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: AppSpacing.sm),
      Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          for (final status in TaskStatus.values)
            ChoiceChip(
              label: Text(status.label, maxLines: 3),
              selected: task.status == status,
              onSelected: _busy
                  ? null
                  : (_) {
                      if (task.status != status) {
                        changeTaskStatus(context, ref, task, status);
                      }
                    },
            ),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      if (task.mode == TaskMode.personal && !task.isCompleted)
        OutlinedButton.icon(
          onPressed: _saving
              ? null
              : () => context.go(
                  Uri(
                    path: '/personal/focus',
                    queryParameters: {'task': task.id},
                  ).toString(),
                ),
          icon: const Icon(Icons.timer_outlined),
          label: const Text('Focus on this task'),
        ),
      TaskCompletionControl(task: task, enabled: !_saving),
      TaskStatusFeedback(task: task),
      if (_deleting) const AppLoader(label: 'Deleting task'),
      if (_error != null) ...[
        const SizedBox(height: AppSpacing.md),
        AppErrorBanner(message: _error!),
        TextButton(
          onPressed: _busy
              ? null
              : () {
                  setState(() {
                    _error = null;
                    _retryChecklist = null;
                  });
                  ref.invalidate(tasksProvider(widget.mode));
                },
          child: const Text('Reload task'),
        ),
      ],
      const SizedBox(height: AppSpacing.lg),
      AppButton(
        label: 'Edit task',
        icon: Icons.edit_outlined,
        onPressed: _busy
            ? null
            : () => context.go(TaskNavigation.edit(task.mode, task.id)),
      ),
      const SizedBox(height: AppSpacing.lg),
      AppButton(
        label: 'Delete task',
        icon: Icons.delete_outline,
        variant: AppButtonVariant.text,
        onPressed: _busy ? null : () => _delete(task),
      ),
      const SizedBox(height: AppSpacing.lg),
      Text(
        ref.watch(persistentTasksEnabledProvider)
            ? 'Saved to your private account.'
            : 'Mock task · Changes last until the app restarts.',
      ),
    ],
  );
}
