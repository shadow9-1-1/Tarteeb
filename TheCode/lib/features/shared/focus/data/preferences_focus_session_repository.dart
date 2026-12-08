import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/domain/repository_failure.dart';
import '../../planning/data/document_codec.dart';
import '../../planning/domain/planning_document.dart';
import '../../planning/domain/planning_repository.dart';
import '../../tasks/domain/task_mode.dart';

/// Offline demo history for both modes remains private to environment and owner.
/// The legacy storage key is retained so existing Personal receipts survive.
class PreferencesFocusSessionRepository
    implements ModeRepository<FocusDocument> {
  PreferencesFocusSessionRepository({
    required this.ownerId,
    required this.namespace,
    SharedPreferencesAsync? preferences,
  }) : _preferences = preferences ?? SharedPreferencesAsync();
  @override
  final String ownerId;
  final String namespace;
  final SharedPreferencesAsync _preferences;
  static final _writes = <String, Future<void>>{};

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = (_writes[_key] ?? Future<void>.value()).then(
      (_) => action(),
    );
    final tail = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    _writes[_key] = tail;
    tail.then((_) {
      if (identical(_writes[_key], tail)) _writes.remove(_key);
    });
    return result;
  }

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
  Future<List<FocusDocument>> list(TaskMode mode) async => List.unmodifiable(
    [
      for (final entry in (await _read()).entries)
        DocumentCodecs.focus.fromJson(
          entry.key,
          ownerId,
          entry.value as Map<String, dynamic>,
        ),
    ].where((entry) => entry.mode == mode),
  );
  @override
  Future<FocusDocument?> fetch(String id, TaskMode mode) async {
    final raw = (await _read())[id];
    final entry = raw == null
        ? null
        : DocumentCodecs.focus.fromJson(
            id,
            ownerId,
            raw as Map<String, dynamic>,
          );
    return entry?.mode == mode ? entry : null;
  }

  @override
  Future<WriteAcknowledgement> create(FocusDocument document) =>
      _serial(() async {
        if (document.metadata.ownerId != ownerId) {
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
      });

  @override
  Future<WriteAcknowledgement> update(FocusDocument document) async =>
      throw const RepositoryFailure(FailureKind.forbidden);
}
