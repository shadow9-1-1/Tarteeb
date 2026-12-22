import '../../planning/domain/planning_document.dart';
import '../../planning/domain/planning_records.dart';
import '../../tasks/domain/task_mode.dart';
import '../../tasks/domain/task_repository.dart';
import '../domain/content_search_repository.dart';

/// Offline preview uses the same task source as the rest of the demo workspace.
class TaskContentSearchRepository implements ContentSearchRepository {
  TaskContentSearchRepository(this.tasks);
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
          notes: task.notes,
          status: task.status,
          completedAt: task.completedAt,
          priority: task.priority,
          dueDate: task.dueDate,
          repeat: task.repeat,
          dueAt: task.dueAt,
          startsAt: task.startsAt,
          endsAt: task.endsAt,
          category: task.category,
          tags: task.tags,
          estimatedMinutes: task.estimatedMinutes,
          checklist: task.checklist,
          courseId: task.courseId,
          projectId: task.projectId,
        ),
    ],
  );
}
