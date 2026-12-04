import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/domain/repository_failure.dart';
import '../../shared/planning/data/document_codec.dart';
import '../../shared/planning/domain/planning_document.dart';
import '../../shared/planning/domain/planning_repository.dart';
import '../../shared/tasks/domain/task_mode.dart';

/// Offline demo history remains private to its environment and owner.
class PreferencesPersonalFocusRepository
    implements ModeRepository<FocusDocument> {
  PreferencesPersonalFocusRepository({
    required this.ownerId,
    required this.namespace,
    SharedPreferencesAsync? preferences,
  }) : _preferences = preferences ?? SharedPreferencesAsync();
  @override
  final String ownerId;
  final String namespace;
  final SharedPreferencesAsync _preferences;
  String get _key =>
      '$namespace.personalFocus.v1.${Uri.encodeComponent(ownerId)}';
  @override
  DocumentMetadata newMetadata() => DocumentMetadata(
    ownerId: ownerId,
    id: 'focus-${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}',
  );
  Future<Map<String, dynamic>> _read() async {
    final raw = await _preferences.getString(_key);
    return raw == null ? {} : jsonDecode(raw) as Map<String, dynamic>;
  }

  @override
  Future<List<FocusDocument>> list(TaskMode mode) async =>
      mode != TaskMode.personal
      ? const []
      : List.unmodifiable([
          for (final entry in (await _read()).entries)
            DocumentCodecs.focus.fromJson(
              entry.key,
              ownerId,
              entry.value as Map<String, dynamic>,
            ),
        ]);
  @override
  Future<FocusDocument?> fetch(String id, TaskMode mode) async {
    if (mode != TaskMode.personal) return null;
    final raw = (await _read())[id];
    return raw == null
        ? null
        : DocumentCodecs.focus.fromJson(
            id,
            ownerId,
            raw as Map<String, dynamic>,
          );
  }

  @override
  Future<WriteAcknowledgement> create(FocusDocument document) async {
    if (document.metadata.ownerId != ownerId ||
        document.mode != TaskMode.personal) {
      throw const RepositoryFailure(FailureKind.forbidden);
    }
    final records = await _read();
    if (records.containsKey(document.metadata.id)) {
      throw const RepositoryFailure(FailureKind.conflict);
    }
    final stamp = DateTime.now().toUtc();
    final saved = PlanningDocument.fromFields(
      DocumentMetadata(
        id: document.metadata.id,
        ownerId: ownerId,
        createdAt: stamp,
        updatedAt: stamp,
      ),
      DocumentKind.focus,
      document.fields,
    ) as FocusDocument;
    records[document.metadata.id] = DocumentCodecs.focus.toJson(saved);
    await _preferences.setString(_key, jsonEncode(records));
    return WriteAcknowledgement(document.metadata.id);
  }

  @override
  Future<WriteAcknowledgement> update(FocusDocument document) async =>
      throw const RepositoryFailure(FailureKind.forbidden);
}
