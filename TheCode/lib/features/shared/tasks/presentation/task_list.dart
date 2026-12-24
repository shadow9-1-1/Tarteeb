import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_empty_state.dart';
import '../../../../core/widgets/repository_state_view.dart';
import '../application/task_providers.dart';
import '../domain/task_mode.dart';
import 'task_navigation.dart';
import 'task_due_date_field.dart';
import 'task_completion_control.dart';
import 'task_overdue_indicator.dart';

/// Shared task sliver, placed after the screen heading in a CustomScrollView.
/// Headers and all async states can scroll together at large text sizes.
class TaskList extends ConsumerWidget {
  const TaskList({required this.mode, super.key});

  final TaskMode mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final tasks = ref.watch(tasksProvider(mode));
    return RepositoryStateView(
      state: tasks,
      sliver: true,
      loadingLabel: context.tr("Loading tasks"),
      errorMessage: context.tr("Tasks could not be loaded. Please try again."),
      onRetry: () => ref.invalidate(tasksProvider(mode)),
      isEmpty: (items) => items.isEmpty,
      empty: AppEmptyState(
        message: context.tr("No tasks yet. Your plans will appear here."),
      ),
      builder: (items) {
        return SliverPadding(
          padding: const EdgeInsets.all(AppSpacing.page),
          sliver: SliverList.separated(
            itemCount: items.length,
            separatorBuilder: (context, index) =>
                const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, index) => Card(
              child: Column(
                children: [
                  ListTile(
                    key: ValueKey(items[index].id),
                    onTap: () => context.go(
                      TaskNavigation.detail(mode, items[index].id),
                    ),
                    trailing: Icon(
                      Icons.chevron_right,
                      color: theme.colorScheme.onSurfaceVariant,
                      size: 20,
                    ),
                    leading: TaskCompletionControl(
                      task: items[index],
                      compact: true,
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 10,
                          runSpacing: 4,
                          children: [
                            Text(
                              context.tr(items[index].status.label),
                              style: theme.textTheme.titleSmall!.copyWith(
                                color: items[index].isCompleted
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              context.tr("{0} priority", [
                                context.tr(items[index].priority.label),
                              ]),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(taskDueLabel(context, items[index])),
                        if (mode == TaskMode.personal &&
                            items[index].checklist.items.isNotEmpty)
                          Text(
                            context.feedback(
                              items[index].checklist.progressLabel,
                            ),
                          ),
                        if (items[index].isAssignment &&
                            items[index].checklist.items.isNotEmpty)
                          Text(
                            context.feedback(
                              items[index].checklist.subtaskProgress,
                            ),
                          ),
                        TaskOverdueIndicator(task: items[index]),
                      ],
                    ),
                    title: Text(
                      items[index].title,
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                  TaskStatusFeedback(task: items[index]),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
