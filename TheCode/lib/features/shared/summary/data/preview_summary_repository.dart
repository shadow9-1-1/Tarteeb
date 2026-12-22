import '../../planning/domain/planning_document.dart';
import '../../planning/domain/planning_repository.dart';
import '../../tasks/domain/task.dart';
import '../../tasks/domain/task_mode.dart';
import '../../tasks/domain/task_repository.dart';
import '../domain/productivity_summary.dart';

class PreviewSummaryRepository implements ProductivitySummaryRepository {
  PreviewSummaryRepository(this.tasks, this.sessions, {this.habits});
  final ModeRepository<HabitDocument>? habits;
  final TaskRepository tasks;
  final ModeRepository<FocusDocument> sessions;
  @override
  String get ownerId => sessions.ownerId;
  @override
  Future<SummaryRecords> read(TaskMode mode) async {
    final values = await Future.wait<Object>([
      tasks.fetchTasks(mode),
      sessions.list(mode),
      if (mode == TaskMode.personal && habits != null) habits!.list(mode),
    ]);
    return SummaryRecords(
      ownerId: ownerId,
      mode: mode,
      timeZone: 'UTC',
      tasks: values[0] as List<Task>,
      sessions: values[1] as List<FocusDocument>,
      habits: values.length > 2 ? values[2] as List<HabitDocument> : const [],
    );
  }
}
