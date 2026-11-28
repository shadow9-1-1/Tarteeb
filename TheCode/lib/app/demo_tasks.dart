import '../features/shared/tasks/domain/task.dart';
import '../features/shared/tasks/domain/task_mode.dart';

/// Fictional fixtures only. Personal is a fixed sample day.
const demoTasks = [
  Task(id: 'demo-1', title: 'Review lecture notes', mode: TaskMode.campus),
  Task(id: 'demo-2', title: 'Plan the study week', mode: TaskMode.campus),
  Task(
    id: 'personal-1',
    title: 'Review the weekly budget',
    mode: TaskMode.personal,
    isCompleted: true,
  ),
  Task(
    id: 'personal-2',
    title: 'Water the balcony plants',
    mode: TaskMode.personal,
    isCompleted: true,
  ),
  Task(
    id: 'personal-3',
    title: 'Pick up groceries',
    mode: TaskMode.personal,
    notes: 'Vegetables, oats, yogurt and coffee. Bring a reusable bag.',
    priority: TaskPriority.high,
  ),
  Task(
    id: 'personal-4',
    title: 'Plan meals for the week',
    mode: TaskMode.personal,
  ),
  Task(id: 'personal-5', title: 'Call family', mode: TaskMode.personal),
  Task(id: 'personal-6', title: 'Prepare for Monday', mode: TaskMode.personal),
];
