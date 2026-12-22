import '../../tasks/domain/task_mode.dart';
import '../domain/planning_document.dart';
import 'document_codec.dart';
import '../../../../core/domain/repository_failure.dart';

// Keep StateError compatibility for raw store clients while repositories expose
// structured failures without matching exception message strings.
class StoreRejection extends StateError {
  StoreRejection(super.message, FailureKind kind, {bool uncertain = false})
    : failure = RepositoryFailure(kind, writeMayHaveCommitted: uncertain);
  final RepositoryFailure failure;
}

/// Internal data-layer port, also used for deterministic acknowledgement tests.
abstract interface class PlanningDocumentStore {
  String get ownerId;
  DocumentMetadata newMetadata({bool profile = false});
  Future<T?> read<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    String id,
  );
  Future<List<T>> list<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    TaskMode mode, {
    String? courseId,
    List<String>? focusTaskIds,
    bool examsOnly = false,
  });
  Future<void> create<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    T document,
  );
  Future<void> update<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    T document,
  );
}
