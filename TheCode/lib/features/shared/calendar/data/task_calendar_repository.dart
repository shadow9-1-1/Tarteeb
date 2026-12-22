import '../../planning/domain/planning_document.dart';
import '../../planning/domain/planning_records.dart';
import '../../planning/domain/planning_repository.dart';
import '../../tasks/domain/task_mode.dart';
import '../../tasks/domain/task_repository.dart';
import '../domain/calendar_repository.dart';

/// Projects the current demo session’s tasks, habits and calendar blocks.
class TaskCalendarRepository implements CalendarRepository {
  TaskCalendarRepository(this.tasks, {this.habits, this.calendar});
  final TaskRepository tasks;
  final ModeRepository<CalendarDocument>? calendar;
  final ModeRepository<HabitDocument>? habits;
  @override
  String get ownerId => 'demo';
  @override
  Future<PlanningRecords> read(TaskMode mode) async => PlanningRecords(
    ownerId: ownerId,
    timeZone: 'UTC',
    calendar: calendar == null ? const [] : await calendar!.list(mode),
    habits: habits == null ? const [] : await habits!.list(mode),
    tasks: [
      for (final task in await tasks.fetchTasks(mode))
        TaskDocument(
          metadata: DocumentMetadata(id: task.id, ownerId: ownerId),
          mode: task.mode,
          projectId: task.projectId,
          title: task.title,
          status: task.status,
          dueAt: task.dueAt,
          dueDate: task.dueDate,
          repeat: task.repeat,
          startsAt: task.startsAt,
          endsAt: task.endsAt,
        ),
    ],
  );
}
