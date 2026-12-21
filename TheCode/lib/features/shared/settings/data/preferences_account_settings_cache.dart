import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../planning/domain/planning_document.dart' show validateDocumentId;
import '../domain/account_settings_repository.dart';
import '../domain/app_settings.dart';
import '../domain/profile_preferences.dart';

/// One complete snapshot per Firebase app and account, separate from demo keys.
class PreferencesAccountSettingsCache implements AccountSettingsCache {
  PreferencesAccountSettingsCache({
    required String namespace,
    SharedPreferencesAsync? preferences,
  }) : _prefix = 'tarteeb.$namespace.account-settings.v1',
       _preferences = preferences ?? SharedPreferencesAsync() {
    if (!RegExp(r'^[a-z][a-z0-9_-]*$').hasMatch(namespace)) {
      throw ArgumentError.value(namespace, 'namespace');
    }
  }

  final String _prefix;
  final SharedPreferencesAsync _preferences;
  Future<void> _writes = Future.value();

  String _key(String owner) {
    validateDocumentId(owner);
    return '$_prefix.${base64Url.encode(utf8.encode(owner))}';
  }

  @override
  Future<AppSettings?> read(String owner) async {
    final key = _key(owner);
    await _writes;
    final raw = (await _preferences.getAll(allowList: {key}))[key];
    if (raw is! String) return null;
    try {
      final fields = jsonDecode(raw);
      // A partial snapshot must not silently select a different mode or zone.
      if (fields is! Map<String, dynamic> ||
          fields.length != 5 ||
          fields['theme'] is! String ||
          fields['lastMode'] is! String ||
          fields['notificationsEnabled'] is! bool ||
          fields['timeZone'] is! String ||
          !ProfilePreferences.validTimeZone(fields['timeZone']) ||
          fields['focusSettings'] is! Map ||
          (fields['focusSettings'] as Map).length !=
              ProfilePreferences.focusFields(FocusSettings.defaults).length) {
        return null;
      }
      return ProfilePreferences.fromFields(fields);
    } on FormatException {
      return null;
    } on ArgumentError {
      return null;
    }
  }

  @override
  Future<void> clear(String owner) {
    final key = _key(owner);
    final removal = _writes.then((_) => _preferences.remove(key));
    _writes = removal.catchError((Object _) {});
    return removal;
  }

  @override
  Future<void> write(String owner, AppSettings settings) async {
    final key = _key(owner);
    final fields = PreferencesPatch(
      theme: settings.theme,
      mode: settings.selectedMode,
      notificationsEnabled: settings.notificationsEnabled,
      timeZone: settings.timeZone,
      focus: settings.focus,
    ).toFields();
    final write = _writes.then(
      (_) => _preferences.setString(key, jsonEncode(fields)),
    );
    _writes = write.catchError((Object _) {});
    await write;
  }
}
