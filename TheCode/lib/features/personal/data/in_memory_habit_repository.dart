import '../../../core/domain/repository_failure.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/domain/task_mode.dart';

/// Session-only demo storage using the same validated, owner-bound documents.
class InMemoryHabitRepository implements ModeRepository<HabitDocument> {
  InMemoryHabitRepository(this.ownerId);
  @override
  final String ownerId;
  final _records = <String, HabitDocument>{};
  int _nextId = 0, _revision = 0;
  @override
  DocumentMetadata newMetadata() =>
      DocumentMetadata(id: 'habit-${++_nextId}', ownerId: ownerId);
  @override
  Future<HabitDocument?> fetch(String id, TaskMode mode) async =>
      mode == TaskMode.personal ? _records[id] : null;
  @override
  Future<List<HabitDocument>> list(TaskMode mode) async => List.unmodifiable(
    mode == TaskMode.personal
        ? _records.values.where((h) => !h.archived)
        : <HabitDocument>[],
  );
  @override
  Future<WriteAcknowledgement> create(HabitDocument document) async =>
      _save(document, true);
  @override
  Future<WriteAcknowledgement> update(HabitDocument document) async =>
      _save(document, false);
  WriteAcknowledgement _save(HabitDocument value, bool create) {
    if (value.metadata.ownerId != ownerId) {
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
    final stamp = DateTime.utc(2026).add(Duration(microseconds: ++_revision));
    _records[value.metadata.id] = PlanningDocument.fromFields(
      DocumentMetadata(
        id: value.metadata.id,
        ownerId: ownerId,
        createdAt: old?.metadata.createdAt ?? stamp,
        updatedAt: stamp,
      ),
      DocumentKind.habit,
      value.fields,
    ) as HabitDocument;
    return WriteAcknowledgement(value.metadata.id);
  }
}
