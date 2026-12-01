import '../../tasks/domain/task_mode.dart';
import 'dashboard.dart';

abstract interface class DashboardRepository {
  String get ownerId;
  Future<DashboardRecords> read(TaskMode mode);
}
