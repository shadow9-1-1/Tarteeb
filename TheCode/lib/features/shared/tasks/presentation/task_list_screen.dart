import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_tokens.dart';
import '../../../../core/widgets/app_button.dart';
import '../domain/task_mode.dart';
import 'task_list.dart';
import 'task_navigation.dart';

class TaskListScreen extends StatelessWidget {
  const TaskListScreen({required this.mode, super.key});
  final TaskMode mode;

  @override
  Widget build(BuildContext context) {
    final label = TaskNavigation.label(mode);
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
                  label: Text('$label dashboard'),
                ),
                Semantics(
                  header: true,
                  child: Text(
                    '$label tasks',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                const Text(
                  'Mock workspace · Changes last until the app restarts.',
                ),
                const SizedBox(height: AppSpacing.md),
                AppButton(
                  label: 'New task',
                  icon: Icons.add,
                  onPressed: () => context.go(TaskNavigation.create(mode)),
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
