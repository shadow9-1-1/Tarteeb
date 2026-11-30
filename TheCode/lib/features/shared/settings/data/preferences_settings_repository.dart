import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../tasks/domain/task_mode.dart';
import '../domain/app_settings.dart';
import '../domain/settings_repository.dart';

class PreferencesSettingsRepository implements SettingsRepository {
  PreferencesSettingsRepository({
    required String namespace,
    SharedPreferencesAsync? preferences,
  }) : _prefix = 'tarteeb.$namespace',
       _preferences = preferences ?? SharedPreferencesAsync() {
    if (!RegExp(r'^[a-z][a-z0-9_-]*$').hasMatch(namespace)) {
      throw ArgumentError.value(
        namespace,
        'namespace',
        'Use a stable environment name.',
      );
    }
  }

  final String _prefix;
  final SharedPreferencesAsync _preferences;
  Future<void> _writes = Future.value();
  String get _themeKey => '$_prefix.settings.v1.theme';
  String get _modeKey => '$_prefix.settings.v1.mode';
  String get _focusKey => '$_prefix.settings.v1.focus';
  String get _navigationKey => '$_prefix.navigation.v1';

  @override
  Future<AppSettings> read() async {
    await _writes;
    // Read untyped values so a wrong platform type is treated as corrupt data,
    // while actual platform/I/O errors still reach the caller for retry.
    final values = await _preferences.getAll(
      allowList: {_themeKey, _modeKey, _focusKey, _navigationKey},
    );
    final focus = _object(values[_focusKey]);
    final defaults = FocusSettings.defaults;
    final legacy = _object(values[_navigationKey]);
    final legacyUri = legacy['location'] is String
        ? Uri.tryParse(legacy['location'] as String)
        : null;
    final legacyPersonal =
        legacyUri != null &&
        !legacyUri.hasScheme &&
        !legacyUri.hasAuthority &&
        (legacyUri.path == '/personal' ||
            legacyUri.path.startsWith('/personal/'));
    return AppSettings(
      theme: switch (values[_themeKey]) {
        'light' => ThemePreference.light,
        'dark' => ThemePreference.dark,
        _ => ThemePreference.system,
      },
      // Old installs retain their mode until the first explicit mode save.
      // A present but corrupt new value uses the default, not stale navigation.
      selectedMode: values.containsKey(_modeKey)
          ? (values[_modeKey] == 'personal'
                ? TaskMode.personal
                : TaskMode.campus)
          : (legacyPersonal ? TaskMode.personal : TaskMode.campus),
      focus: FocusSettings(
        sessionMinutes: _integer(
          focus['sessionMinutes'],
          1,
          180,
          defaults.sessionMinutes,
        ),
        shortBreakMinutes: _integer(
          focus['shortBreakMinutes'],
          1,
          60,
          defaults.shortBreakMinutes,
        ),
        longBreakMinutes: _integer(
          focus['longBreakMinutes'],
          1,
          60,
          defaults.longBreakMinutes,
        ),
        sessionsBeforeLongBreak: _integer(
          focus['sessionsBeforeLongBreak'],
          1,
          12,
          defaults.sessionsBeforeLongBreak,
        ),
        autoStartBreaks: _boolean(
          focus['autoStartBreaks'],
          defaults.autoStartBreaks,
        ),
        autoStartSessions: _boolean(
          focus['autoStartSessions'],
          defaults.autoStartSessions,
        ),
        soundEnabled: _boolean(focus['soundEnabled'], defaults.soundEnabled),
      ),
    );
  }

  static Map<String, dynamic> _object(Object? raw) {
    if (raw is! String) return const {};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : const {};
    } on FormatException {
      return const {};
    }
  }

  static int _integer(Object? value, int min, int max, int fallback) =>
      value is int && value >= min && value <= max ? value : fallback;
  static bool _boolean(Object? value, bool fallback) =>
      value is bool ? value : fallback;

  Future<void> _save(String key, String value) {
    final write = _writes.then((_) => _preferences.setString(key, value));
    // A failure is reported to its caller but does not poison later writes.
    _writes = write.catchError((Object _) {});
    return write;
  }

  @override
  Future<void> setTheme(ThemePreference theme) =>
      _save(_themeKey, switch (theme) {
        ThemePreference.system => 'system',
        ThemePreference.light => 'light',
        ThemePreference.dark => 'dark',
      });

  @override
  Future<void> setSelectedMode(TaskMode mode) => _save(_modeKey, switch (mode) {
    TaskMode.campus => 'campus',
    TaskMode.personal => 'personal',
  });

  @override
  Future<void> setFocus(FocusSettings settings) => _save(
    _focusKey,
    jsonEncode({
      'sessionMinutes': settings.sessionMinutes,
      'shortBreakMinutes': settings.shortBreakMinutes,
      'longBreakMinutes': settings.longBreakMinutes,
      'sessionsBeforeLongBreak': settings.sessionsBeforeLongBreak,
      'autoStartBreaks': settings.autoStartBreaks,
      'autoStartSessions': settings.autoStartSessions,
      'soundEnabled': settings.soundEnabled,
    }),
  );
}
