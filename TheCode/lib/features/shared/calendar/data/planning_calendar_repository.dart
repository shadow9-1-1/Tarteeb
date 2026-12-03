import '../../dashboard/data/planning_dashboard_repository.dart';
import '../../planning/domain/planning_records.dart';
import '../../planning/domain/planning_repository.dart';
import '../../tasks/domain/task_mode.dart';
import '../domain/calendar_repository.dart';

/// Reuses the validated owner-bound snapshot reader used by dashboard totals.
class PlanningCalendarRepository implements CalendarRepository {
  PlanningCalendarRepository(PlanningRepositories repositories)
    : _reader = PlanningDashboardRepository(repositories);
  final PlanningDashboardRepository _reader;
  @override
  String get ownerId => _reader.ownerId;
  @override
  Future<PlanningRecords> read(TaskMode mode) => _reader.read(mode);
}
