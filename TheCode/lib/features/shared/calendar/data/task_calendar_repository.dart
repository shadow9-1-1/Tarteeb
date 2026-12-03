import '../../planning/domain/planning_document.dart';
import '../../planning/domain/planning_records.dart';
import '../../tasks/domain/task_mode.dart';
import '../../tasks/domain/task_repository.dart';
import '../domain/calendar_repository.dart';

/// Session-only demo: projects the actual task repository, never sample counts.
class TaskCalendarRepository implements CalendarRepository {
  TaskCalendarRepository(this.tasks);
  final TaskRepository tasks;
  @override
  String get ownerId => 'demo';
  @override
  Future<PlanningRecords> read(TaskMode mode) async => PlanningRecords(
    ownerId: ownerId,
    timeZone: 'UTC',
    tasks: [
      for (final task in await tasks.fetchTasks(mode))
        TaskDocument(
          metadata: DocumentMetadata(id: task.id, ownerId: ownerId),
          mode: task.mode,
          title: task.title,
          status: task.status,
          dueAt: task.dueAt,
          dueDate: task.dueDate,
          startsAt: task.startsAt,
          endsAt: task.endsAt,
        ),
    ],
  );
}
