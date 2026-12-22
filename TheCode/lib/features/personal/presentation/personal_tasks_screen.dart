import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/app_strings.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/presentation/task_list_screen.dart';
import 'personal_projects_screen.dart';
import '../../shared/tasks/presentation/task_order_screen.dart';

class PersonalTasksScreen extends StatelessWidget {
  const PersonalTasksScreen({super.key});

  @override
  Widget build(BuildContext context) => TaskListScreen(
    mode: TaskMode.personal,
    additionalAction: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        const ProjectsButton(),
        const TaskOrderButton(mode: TaskMode.personal),
        OutlinedButton.icon(
          onPressed: () => context.push('/personal/eisenhower'),
          icon: const Icon(Icons.grid_view_rounded),
          label: Text(context.tr('Eisenhower matrix')),
        ),
      ],
    ),
  );
}
