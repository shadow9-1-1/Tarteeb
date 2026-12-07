import '../../tasks/domain/task_mode.dart';

/// Optional capability for a session-only read cache. Refresh always bypasses it.
abstract interface class DashboardCacheControl {
  void invalidate(TaskMode mode);
  bool wasCacheHit(TaskMode mode);
}
