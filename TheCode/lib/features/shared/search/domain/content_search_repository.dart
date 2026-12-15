import '../../planning/domain/planning_records.dart';
import '../../tasks/domain/task_mode.dart';

/// Reads complete, unarchived content for one authenticated owner and mode.
abstract interface class ContentSearchRepository {
  String get ownerId;
  Future<PlanningRecords> read(TaskMode mode);
}
