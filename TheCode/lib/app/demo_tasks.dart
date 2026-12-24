import '../features/shared/tasks/domain/task.dart';
import '../features/shared/tasks/domain/task_mode.dart';

// Fictional fixtures use the demo profile's UTC day.
DateTime _at(int hour) {
  final now = DateTime.now().toUtc();
  return DateTime.utc(now.year, now.month, now.day, hour);
}

final demoTasks = [
  Task(
    id: 'demo-1',
    title: 'Review lecture notes',
    dueAt: _at(10),
    status: TaskStatus.inProgress,
    attributes: TaskAttributes(category: 'Daily study'),
    mode: TaskMode.campus,
  ),
  Task(
    id: 'demo-2',
    title: 'Plan the study week',
    dueAt: _at(12),
    attributes: TaskAttributes(category: 'Daily study'),
    mode: TaskMode.campus,
  ),
  Task(
    id: 'personal-1',
    title: 'Review the weekly budget',
    dueAt: _at(14),
    attributes: TaskAttributes(category: 'Home'),
    mode: TaskMode.personal,
    isCompleted: true,
  ),
  Task(
    id: 'personal-2',
    title: 'Water the balcony plants',
    dueAt: _at(16),
    attributes: TaskAttributes(category: 'Home'),
    mode: TaskMode.personal,
    isCompleted: true,
  ),
  Task(
    id: 'personal-3',
    title: 'Pick up groceries',
    dueAt: _at(17),
    checklist: TaskChecklist(const [
      ChecklistItem(id: 'fruit', title: 'Fruit', isCompleted: true),
      ChecklistItem(id: 'coffee', title: 'Coffee', isCompleted: true),
      ChecklistItem(id: 'oats', title: 'Oats'),
    ]),
    status: TaskStatus.inProgress,
    attributes: TaskAttributes(category: 'Shopping'),
    mode: TaskMode.personal,
    notes: 'Vegetables, oats, yogurt and coffee. Bring a reusable bag.',
    priority: TaskPriority.high,
  ),
  Task(
    id: 'personal-4',
    title: 'Plan meals for the week',
    attributes: TaskAttributes(category: 'Home'),
    mode: TaskMode.personal,
  ),
  Task(
    id: 'personal-5',
    title: 'Call family',
    attributes: TaskAttributes(category: 'Family'),
    mode: TaskMode.personal,
  ),
  Task(
    id: 'personal-6',
    title: 'Prepare for Monday',
    attributes: TaskAttributes(category: 'Daily study'),
    mode: TaskMode.personal,
  ),
];
