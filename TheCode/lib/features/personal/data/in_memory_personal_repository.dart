import '../../../core/domain/repository_failure.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/domain/task_mode.dart';
import '../../shared/tasks/domain/task_repository.dart';

/// Session-only demo storage using the same validated, owner-bound documents.
abstract class InMemoryPersonalRepository<T extends PlanningDocument>
    implements ModeRepository<T> {
  InMemoryPersonalRepository(this.ownerId, this._prefix, {this.clock});
  final DateTime Function()? clock;
  final String _prefix;
  @override
  final String ownerId;
  final _records = <String, T>{};
  int _nextId = 0, _revision = 0;
  @override
  DocumentMetadata newMetadata() =>
      DocumentMetadata(id: '$_prefix-${++_nextId}', ownerId: ownerId);
  @override
  Future<T?> fetch(String id, TaskMode mode) async =>
      mode == TaskMode.personal ? _records[id] : null;
  @override
  Future<List<T>> list(TaskMode mode) async => List.unmodifiable(
    mode == TaskMode.personal
        ? _records.values.where((h) => !h.archived)
        : <T>[],
  );
  @override
  Future<WriteAcknowledgement> create(T document) async =>
      _save(document, true);
  @override
  Future<WriteAcknowledgement> update(T document) async =>
      _save(document, false);
  Future<WriteAcknowledgement> _save(T value, bool create) async {
    if (value.metadata.ownerId != ownerId || value.mode != TaskMode.personal) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    final old = _records[value.metadata.id];
    if (create && old != null) {
      throw const RepositoryFailure(FailureKind.conflict);
    }
    if (!create && old == null) {
      throw const RepositoryFailure(FailureKind.notFound);
    }
    if (!create && old!.metadata.updatedAt != value.metadata.updatedAt) {
      throw const RepositoryFailure(FailureKind.conflict);
    }
    final stamp =
        clock?.call().toUtc() ??
        DateTime.utc(2026).add(Duration(microseconds: ++_revision));
    _records[value.metadata.id] = PlanningDocument.fromFields(
      DocumentMetadata(
        id: value.metadata.id,
        ownerId: ownerId,
        createdAt: old?.metadata.createdAt ?? stamp,
        updatedAt: stamp,
      ),
      value.kind,
      value.fields,
    ) as T;
    return WriteAcknowledgement(value.metadata.id);
  }
}

class InMemoryQuickNoteRepository
    extends InMemoryPersonalRepository<QuickNoteDocument> {
  InMemoryQuickNoteRepository(
    String ownerId,
    this.tasks,
    DateTime Function() clock,
  ) : super(ownerId, 'note', clock: clock);
  final TaskRepository tasks;

  @override
  Future<WriteAcknowledgement> _save(
    QuickNoteDocument value,
    bool create,
  ) async {
    if (value.taskId case final id?) {
      final available = await tasks.fetchTasks(TaskMode.personal);
      if (!available.any((t) => t.mode == TaskMode.personal && t.id == id)) {
        throw const RepositoryFailure(FailureKind.conflict);
      }
    }
    return super._save(value, create);
  }
}

class InMemoryProjectRepository
    extends InMemoryPersonalRepository<ProjectDocument> {
  InMemoryProjectRepository(String ownerId) : super(ownerId, 'project');
}

class InMemoryRoutineRepository
    extends InMemoryPersonalRepository<RoutineDocument> {
  InMemoryRoutineRepository(String ownerId) : super(ownerId, 'routine');
}

class InMemoryGoalRepository extends InMemoryPersonalRepository<GoalDocument> {
  InMemoryGoalRepository(String ownerId) : super(ownerId, 'goal');
}

class InMemoryTimeBlockRepository
    extends InMemoryPersonalRepository<CalendarDocument> {
  InMemoryTimeBlockRepository(String ownerId) : super(ownerId, 'block');
}
