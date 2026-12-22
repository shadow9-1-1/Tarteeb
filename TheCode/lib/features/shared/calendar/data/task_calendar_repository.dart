import '../../planning/domain/planning_document.dart';
import '../../planning/domain/planning_records.dart';
import '../../planning/domain/planning_repository.dart';
import '../../tasks/domain/task_mode.dart';
import '../../tasks/domain/task_repository.dart';
import '../domain/calendar_repository.dart';

/// Projects the current demo session’s tasks, habits and calendar blocks.
class TaskCalendarRepository implements CalendarRepository {
  TaskCalendarRepository(
    this.tasks, {
    this.habits,
    this.calendar,
    this.campusSchedule,
  });
  final Future<PlanningRecords> Function()? campusSchedule;
  final TaskRepository tasks;
  final ModeRepository<CalendarDocument>? calendar;
  final ModeRepository<HabitDocument>? habits;
  @override
  String get ownerId => 'demo';
  @override
  Future<PlanningRecords> read(TaskMode mode) async {
    final sample = mode == TaskMode.campus
        ? await campusSchedule?.call()
        : null;
    return PlanningRecords(
      ownerId: ownerId,
      timeZone: 'UTC',
      courses: sample?.courses ?? const [],
      meetings: sample?.meetings ?? const [],
      calendar: [
        ...?sample?.calendar,
        if (calendar != null) ...await calendar!.list(mode),
      ],
      habits: habits == null ? const [] : await habits!.list(mode),
      tasks: [
        for (final task in await tasks.fetchTasks(mode))
          TaskDocument(
            metadata: DocumentMetadata(
              id: task.id,
              ownerId: ownerId,
              updatedAt: task.revision,
            ),
            mode: task.mode,
            priority: task.priority,
            estimatedMinutes: task.estimatedMinutes,
            courseId: task.courseId,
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
}
