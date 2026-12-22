import 'package:flutter/material.dart';

import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/presentation/task_list_screen.dart';
import 'personal_projects_screen.dart';
import '../../shared/tasks/presentation/task_order_screen.dart';

class PersonalTasksScreen extends StatelessWidget {
  const PersonalTasksScreen({super.key});

  @override
  Widget build(BuildContext context) => const TaskListScreen(
    mode: TaskMode.personal,
    additionalAction: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ProjectsButton(),
        TaskOrderButton(mode: TaskMode.personal),
      ],
    ),
  );
}
