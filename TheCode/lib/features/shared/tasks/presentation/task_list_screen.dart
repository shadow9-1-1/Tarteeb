import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/app_strings.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/workspace_actions.dart';
import '../../../../core/widgets/app_button.dart';
import '../domain/task_mode.dart';
import '../application/task_providers.dart';
import 'task_list.dart';
import 'task_navigation.dart';

class TaskListScreen extends ConsumerWidget {
  const TaskListScreen({
    required this.mode,
    this.additionalActions = const [],
    super.key,
  });
  final TaskMode mode;
  final List<Widget> additionalActions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.page),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextButton.icon(
                  onPressed: () => context.go('/${mode.name}'),
                  icon: const Icon(Icons.arrow_back),
                  label: Text(context.tr('Home')),
                ),
                Semantics(
                  header: true,
                  child: Text(
                    context.tr('Tasks'),
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  ref.watch(persistentTasksEnabledProvider)
                      ? context.tr("Your private tasks")
                      : context.tr(
                          "Mock workspace · Changes last until the app restarts.",
                        ),
                  style: Theme.of(context).textTheme.bodyMedium!.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                WorkspaceActions(
                  children: [
                    AppButton(
                      label: context.tr("New task"),
                      icon: Icons.add,
                      onPressed: () => context.go(TaskNavigation.create(mode)),
                    ),
                    ...additionalActions,
                  ],
                ),
              ],
            ),
          ),
        ),
        TaskList(mode: mode),
      ],
    );
  }
}
