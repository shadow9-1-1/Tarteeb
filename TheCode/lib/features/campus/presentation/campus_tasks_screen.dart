import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/presentation/task_list_screen.dart';
import '../../shared/tasks/presentation/task_order_screen.dart';
import '../../shared/tasks/application/task_providers.dart';

class CampusTasksScreen extends ConsumerWidget {
  const CampusTasksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => TaskListScreen(
    mode: TaskMode.campus,
    additionalAction: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        const TaskOrderButton(mode: TaskMode.campus),
        if (ref.watch(persistentTasksEnabledProvider)) ...[
          OutlinedButton.icon(
            onPressed: () => context.go('/campus/reminders'),
            icon: const Icon(Icons.notifications_outlined),
            label: Text(context.tr("Campus reminders")),
          ),
          OutlinedButton.icon(
            onPressed: () => context.go('/campus/assignments'),
            icon: const Icon(Icons.sort),
            label: Text(context.tr("View assignments")),
          ),
          OutlinedButton.icon(
            onPressed: () => context.go('/campus/assignments/new'),
            icon: const Icon(Icons.assignment_outlined),
            label: Text(context.tr("New assignment")),
          ),
        ],
      ],
    ),
  );
}
