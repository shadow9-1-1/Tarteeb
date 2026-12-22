import 'dart:async';

import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/planning_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import 'planning_documents.dart';

class ControlledPlanningStore implements PlanningDocumentStore {
  ControlledPlanningStore([this.ownerId = 'alice'])
    : records = sampleDocuments(ownerId);
  @override
  final String ownerId;
  final List<PlanningDocument> records;
  Object? readError, writeError;
  Completer<void>? writeGate;
  Completer<void>? readGate;
  int writes = 0;
  final reads = <TaskMode, int>{};
  @override
  DocumentMetadata newMetadata({bool profile = false}) =>
      DocumentMetadata(id: profile ? ownerId : 'new-record', ownerId: ownerId);
  @override
  Future<T?> read<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    String id,
  ) async {
    await readGate?.future;
    if (readError != null) throw readError!;
    for (final record in records) {
      if (record.kind == codec.kind && record.metadata.id == id) {
        return record as T;
      }
    }
    return null;
  }

  @override
  Future<List<T>> list<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    TaskMode mode, {
    String? courseId,
    List<String>? focusTaskIds,
    bool examsOnly = false,
  }) async {
    reads[mode] = (reads[mode] ?? 0) + 1;
    await readGate?.future;
    if (readError != null) throw readError!;
    return records
        .where((r) => r.kind == codec.kind && r.mode == mode && !r.archived)
        .where((r) => courseId == null || r.fields['courseId'] == courseId)
        .where(
          (r) =>
              focusTaskIds == null || focusTaskIds.contains(r.fields['taskId']),
        )
        .where((r) => !examsOnly || r.fields['eventType'] == 'exam')
        .cast<T>()
        .toList();
  }

  @override
  Future<void> create<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    T document,
  ) async {
    writes++;
    await writeGate?.future;
    if (writeError != null) throw writeError!;
    records.add(document);
  }

  @override
  Future<void> update<T extends PlanningDocument>(
    DocumentCodec<T> codec,
    T document,
  ) async {
    writes++;
    await writeGate?.future;
    if (writeError != null) throw writeError!;
    records.removeWhere(
      (r) => r.kind == codec.kind && r.metadata.id == document.metadata.id,
    );
    records.add(document);
  }
}
