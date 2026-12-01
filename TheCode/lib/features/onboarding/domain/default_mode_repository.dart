import '../../shared/tasks/domain/task_mode.dart';

/// The current ready account owns every read/write; forms never supply a UID.
abstract interface class DefaultModeRepository {
  String? get ownerId;
  Stream<String?> get sessionChanges;
  Future<TaskMode?> read();

  /// Idempotently records the initial choice, returning the committed choice.
  Future<TaskMode> select(TaskMode mode);
}

class DefaultModeFailure implements Exception {
  const DefaultModeFailure(this.message);
  final String message;
}
