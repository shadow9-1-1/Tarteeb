import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/reminder.dart';

/// Device-local intent journal; owner IDs are never inferred from the last login.
class PreferencesReminderRepository implements ReminderRepository {
  PreferencesReminderRepository({
    required String namespace,
    SharedPreferencesAsync? preferences,
  }) : _key = '$namespace.reminders.v1',
       _preferences = preferences ?? SharedPreferencesAsync();
  final String _key;
  final SharedPreferencesAsync _preferences;
  Future<Map<String, dynamic>> _load() async {
    final raw = await _preferences.getString(_key);
    if (raw == null) return {'next': 1, 'records': <dynamic>[]};
    final data = jsonDecode(raw) as Map<String, dynamic>;
    if (data['next'] is! int || data['records'] is! List) {
      throw const FormatException('Invalid reminder storage.');
    }
    return data;
  }

  Future<void> _write(Map<String, dynamic> data) =>
      _preferences.setString(_key, jsonEncode(data));
  @override
  Future<List<Reminder>> read(String owner) async => List.unmodifiable(
    ((await _load())['records'] as List)
        .map((r) => Reminder.fromJson(r as Map<String, dynamic>))
        .where((r) => r.owner == owner),
  );
  @override
  Future<int> allocateId() async {
    final data = await _load();
    final id = data['next'] as int;
    if (id < 1 || id >= 2147483647) {
      throw StateError('Reminder ID capacity reached.');
    }
    data['next'] = id + 1;
    await _write(data);
    return id;
  }

  @override
  Future<void> save(Reminder reminder) async {
    final data = await _load();
    final items = data['records'] as List;
    items.removeWhere((raw) {
      final r = Reminder.fromJson(raw as Map<String, dynamic>);
      return r.owner == reminder.owner && r.source.key == reminder.source.key;
    });
    items.add(reminder.toJson());
    await _write(data);
  }

  @override
  Future<void> delete(String owner, String key) async {
    final data = await _load();
    (data['records'] as List).removeWhere((raw) {
      final r = Reminder.fromJson(raw as Map<String, dynamic>);
      return r.owner == owner && r.source.key == key;
    });
    await _write(data);
  }
}
