import '../../planning/domain/planning_records.dart';
import '../../tasks/domain/task_mode.dart';

abstract interface class CalendarRepository {
  String get ownerId;
  Future<PlanningRecords> read(TaskMode mode);
}
