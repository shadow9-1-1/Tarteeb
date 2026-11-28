import 'package:flutter/material.dart';

import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/presentation/task_list_screen.dart';

class CampusTasksScreen extends StatelessWidget {
  const CampusTasksScreen({super.key});

  @override
  Widget build(BuildContext context) =>
      const TaskListScreen(mode: TaskMode.campus);
}
