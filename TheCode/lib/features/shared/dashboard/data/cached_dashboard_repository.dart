import '../../../../core/domain/repository_failure.dart';
import '../../tasks/domain/task_mode.dart';
import '../domain/dashboard.dart';
import '../domain/dashboard_cache_control.dart';
import '../domain/dashboard_repository.dart';

/// At most one complete snapshot per mode, for one login. Never persisted.
/// Failed/partial reads are not cached and never fall back to an older snapshot.
class CachedDashboardRepository
    implements DashboardRepository, DashboardCacheControl {
  CachedDashboardRepository(
    this.source, {
    this.maxAge = const Duration(seconds: 60),
    DateTime Function()? clock,
    int Function(TaskMode)? revision,
    bool Function()? isCurrent,
  }) : _clock = clock ?? DateTime.now,
       _revision = revision ?? ((_) => 0),
       _isCurrent = isCurrent ?? (() => true),
       ownerId = source.ownerId;

  final DashboardRepository source;
  final Duration maxAge;
  final DateTime Function() _clock;
  final int Function(TaskMode) _revision;
  final bool Function() _isCurrent;
  @override
  final String ownerId;
  final _entries =
      <TaskMode, ({DashboardRecords records, DateTime at, int revision})>{};
  final _pending =
      <
        TaskMode,
        ({Object token, int revision, Future<DashboardRecords> future})
      >{};
  final _hits = <TaskMode, bool>{};
  bool _disposed = false;

  void _check() {
    if (_disposed || !_isCurrent() || source.ownerId != ownerId) {
      throw const RepositoryFailure(FailureKind.unauthenticated);
    }
  }

  @override
  Future<DashboardRecords> read(TaskMode mode) async {
    _check();
    final revision = _revision(mode);
    final entry = _entries[mode];
    final age = entry == null ? null : _clock().difference(entry.at);
    if (entry != null &&
        entry.revision == revision &&
        !age!.isNegative &&
        age < maxAge) {
      _hits[mode] = true;
      return entry.records;
    }
    _hits[mode] = false;
    _entries.remove(mode);
    final pending = _pending[mode];
    if (pending != null && pending.revision == revision) return pending.future;
    final token = Object();
    final future = _load(mode, revision, token);
    _pending[mode] = (token: token, revision: revision, future: future);
    return future;
  }

  Future<DashboardRecords> _load(
    TaskMode mode,
    int revision,
    Object token,
  ) async {
    try {
      // Normalize synchronous adapter failures too, so pending bookkeeping is
      // installed before either completion path runs.
      final records = await Future.sync(() => source.read(mode));
      _check();
      if (_pending[mode]?.token != token || _revision(mode) != revision) {
        throw const RepositoryFailure(FailureKind.conflict);
      }
      if (records.ownerId != ownerId) {
        throw const RepositoryFailure(FailureKind.forbidden);
      }
      _entries[mode] = (records: records, at: _clock(), revision: revision);
      return records;
    } finally {
      if (_pending[mode]?.token == token) _pending.remove(mode);
    }
  }

  @override
  void invalidate(TaskMode mode) {
    _entries.remove(mode);
    _pending.remove(mode);
    _hits.remove(mode);
  }

  @override
  bool wasCacheHit(TaskMode mode) => !_disposed && (_hits[mode] ?? false);

  void dispose() {
    _disposed = true;
    _entries.clear();
    _pending.clear();
    _hits.clear();
  }
}
