import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../planning/domain/planning_document.dart' show validateDocumentId;
import '../domain/language_repository.dart';

class PreferencesLanguageRepository implements LanguageRepository {
  PreferencesLanguageRepository(
    String namespace, {
    SharedPreferencesAsync? preferences,
  }) : _prefix = 'tarteeb.$namespace.language.v1',
       _preferences = preferences ?? SharedPreferencesAsync() {
    if (!RegExp(r'^[a-z][a-z0-9_-]*$').hasMatch(namespace)) {
      throw ArgumentError.value(namespace, 'namespace');
    }
  }

  final String _prefix;
  final SharedPreferencesAsync _preferences;
  Future<void> _writes = Future.value();

  String _key(String? owner) {
    if (owner == null) return '$_prefix.public';
    validateDocumentId(owner);
    return '$_prefix.owner.${base64Url.encode(utf8.encode(owner))}';
  }

  @override
  Future<AppLanguage> read(String? owner) async {
    await _writes;
    final key = _key(owner);
    final fallback = _key(null);
    final fields = await _preferences.getAll(allowList: {key, fallback});
    final code = fields[key] ?? fields[fallback];
    return AppLanguage.values.firstWhere(
      (language) => language.name == code,
      orElse: () => AppLanguage.system,
    );
  }

  Future<void> _enqueue(Future<void> Function() action) {
    final operation = _writes.then((_) => action());
    _writes = operation.catchError((Object _) {});
    return operation;
  }

  @override
  Future<void> write(String? owner, AppLanguage language) =>
      _enqueue(() => _preferences.setString(_key(owner), language.name));

  @override
  Future<void> clear(String owner) =>
      _enqueue(() => _preferences.remove(_key(owner)));
}
