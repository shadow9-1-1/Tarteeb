import '../../../../core/domain/repository_failure.dart';
import '../../planning/domain/planning_document.dart';
import '../../planning/domain/planning_repository.dart';
import '../../tasks/domain/task_mode.dart';
import '../domain/productivity_summary.dart';

class PlanningSummaryRepository implements ProductivitySummaryRepository {
  PlanningSummaryRepository(this.repositories);
  final PlanningRepositories repositories;
  @override
  String get ownerId => repositories.profile.ownerId;
  @override
  Future<SummaryRecords> read(TaskMode mode) async {
    final r = repositories;
    if (r.tasks.ownerId != ownerId ||
        r.focus.ownerId != ownerId ||
        mode == TaskMode.personal && r.habits.ownerId != ownerId) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    final values = await Future.wait<Object?>([
      r.profile.fetch(),
      r.tasks.list(mode),
      r.focus.list(mode),
      if (mode == TaskMode.personal) r.habits.list(mode),
    ]);
    final profile = values[0] as UserDocument?;
    if (profile == null) throw const RepositoryFailure(FailureKind.notFound);
    final tasks = values[1] as List<TaskDocument>;
    final sessions = values[2] as List<FocusDocument>;
    if (profile.metadata.ownerId != ownerId ||
        [...tasks, ...sessions].any(
          (record) => record.metadata.ownerId != ownerId || record.mode != mode,
        )) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    return SummaryRecords(
      ownerId: ownerId,
      mode: mode,
      timeZone: profile.timeZone,
      tasks: tasks
          .where((task) => !task.archived)
          .map((task) => task.toDomain())
          .toList(),
      sessions: sessions,
      habits: mode == TaskMode.personal
          ? values[3] as List<HabitDocument>
          : const [],
    );
  }
}
