import '../../../../core/domain/repository_failure.dart';
import '../../planning/domain/planning_document.dart';
import '../../planning/domain/planning_repository.dart';
import '../../tasks/domain/task_mode.dart';
import '../domain/dashboard.dart';
import '../domain/dashboard_repository.dart';
import '../../search/domain/content_search_repository.dart';

class PlanningDashboardRepository
    implements DashboardRepository, ContentSearchRepository {
  PlanningDashboardRepository(this.repositories);
  final PlanningRepositories repositories;
  @override
  String get ownerId => repositories.profile.ownerId;
  @override
  Future<DashboardRecords> read(TaskMode mode) async {
    final r = repositories;
    if ([
      r.tasks.ownerId,
      r.courses.ownerId,
      r.meetings.ownerId,
      r.habits.ownerId,
      r.focus.ownerId,
      r.calendar.ownerId,
    ].any((owner) => owner != ownerId)) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    final values = await Future.wait<Object?>([
      r.profile.fetch(),
      r.tasks.list(mode),
      r.calendar.list(mode),
      r.focus.list(mode),
      if (mode == TaskMode.campus) r.courses.list(mode),
      if (mode == TaskMode.campus) r.meetings.list(mode),
      if (mode == TaskMode.personal) r.habits.list(mode),
    ]);
    final profile = values[0] as UserDocument?;
    if (profile == null) throw const RepositoryFailure(FailureKind.notFound);
    if (profile.metadata.ownerId != ownerId) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    return DashboardRecords(
      ownerId: ownerId,
      timeZone: profile.timeZone,
      tasks: values[1] as List<TaskDocument>,
      calendar: values[2] as List<CalendarDocument>,
      focus: values[3] as List<FocusDocument>,
      courses: mode == TaskMode.campus
          ? values[4] as List<CourseDocument>
          : const [],
      meetings: mode == TaskMode.campus
          ? values[5] as List<MeetingDocument>
          : const [],
      habits: mode == TaskMode.personal
          ? values[4] as List<HabitDocument>
          : const [],
    );
  }
}
