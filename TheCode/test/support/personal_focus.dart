import 'dart:async';

import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

class MemoryFocusHistory implements ModeRepository<FocusDocument> {
  MemoryFocusHistory([this.ownerId = 'alice']);
  @override
  final String ownerId;
  final records = <String, FocusDocument>{};
  int nextId = 0, writes = 0;
  bool failRead = false, failWrite = false, loseAcknowledgement = false;
  Completer<void>? gate;
  @override
  DocumentMetadata newMetadata() =>
      DocumentMetadata(id: 'session-${++nextId}', ownerId: ownerId);
  @override
  Future<List<FocusDocument>> list(TaskMode mode) async {
    if (failRead) throw const RepositoryFailure(FailureKind.network);
    return List.unmodifiable(records.values.where((r) => r.mode == mode));
  }

  @override
  Future<FocusDocument?> fetch(String id, TaskMode mode) async {
    if (failRead) throw const RepositoryFailure(FailureKind.network);
    return records[id]?.mode == mode ? records[id] : null;
  }

  @override
  Future<WriteAcknowledgement> create(FocusDocument document) async {
    writes++;
    await gate?.future;
    if (failWrite) throw const RepositoryFailure(FailureKind.network);
    if (document.metadata.ownerId != ownerId) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    if (records.containsKey(document.metadata.id)) {
      throw const RepositoryFailure(FailureKind.conflict);
    }
    records[document.metadata.id] = document;
    if (loseAcknowledgement) {
      throw const RepositoryFailure(
        FailureKind.network,
        writeMayHaveCommitted: true,
      );
    }
    return WriteAcknowledgement(document.metadata.id);
  }

  @override
  Future<WriteAcknowledgement> update(FocusDocument document) async =>
      throw UnimplementedError();
}
