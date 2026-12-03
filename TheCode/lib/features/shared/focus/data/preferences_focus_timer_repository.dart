import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/focus_timer.dart';

/// Each account has a separate device-local slot, partitioned by environment.
class PreferencesFocusTimerRepository implements FocusTimerRepository {
  PreferencesFocusTimerRepository({
    required this.namespace,
    SharedPreferencesAsync? preferences,
  }) : _preferences = preferences ?? SharedPreferencesAsync();
  final String namespace;
  final SharedPreferencesAsync _preferences;
  String _key(String owner) {
    if (owner.trim().isEmpty) throw ArgumentError('An owner is required.');
    return '$namespace.focusTimer.v1.${Uri.encodeComponent(owner)}';
  }

  @override
  Future<FocusTimer?> read(String owner) async {
    final raw = await _preferences.getString(_key(owner));
    if (raw == null) return null;
    final timer = FocusTimer.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    if (timer.owner != owner) {
      throw const FormatException('Timer owner mismatch.');
    }
    return timer;
  }

  @override
  Future<void> save(FocusTimer timer) =>
      _preferences.setString(_key(timer.owner), jsonEncode(timer.toJson()));
  @override
  Future<void> clear(String owner) => _preferences.remove(_key(owner));
}
