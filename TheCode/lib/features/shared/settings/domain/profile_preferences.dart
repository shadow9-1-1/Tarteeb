import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../../tasks/domain/task_mode.dart';
import 'app_settings.dart';

abstract final class ProfilePreferences {
  static String? displayNameError(String? value) {
    final name = (value ?? '').trim();
    if (name.isEmpty) return 'Enter a display name.';
    if (name.length > 80) return 'Use 80 characters or fewer.';
    return null;
  }

  static bool _zonesLoaded = false;
  static bool validTimeZone(String value) {
    if (!_zonesLoaded) {
      tz_data.initializeTimeZones();
      _zonesLoaded = true;
    }
    return tz.timeZoneDatabase.locations.containsKey(value);
  }

  static Map<String, Object?> focusFields(FocusSettings focus) => {
    'sessionMinutes': focus.sessionMinutes,
    'shortBreakMinutes': focus.shortBreakMinutes,
    'longBreakMinutes': focus.longBreakMinutes,
    'sessionsBeforeLongBreak': focus.sessionsBeforeLongBreak,
    'autoStartBreaks': focus.autoStartBreaks,
    'autoStartSessions': focus.autoStartSessions,
    'soundEnabled': focus.soundEnabled,
  };

  /// Missing individual values use defaults; present invalid values fail closed.
  static FocusSettings focusFromFields(Object? raw) {
    if (raw is! Map ||
        raw.keys.any(
          (key) => !focusFields(FocusSettings.defaults).containsKey(key),
        )) {
      throw const FormatException('Invalid focus settings.');
    }
    final fields = {...focusFields(FocusSettings.defaults), ...raw};
    try {
      return FocusSettings(
        sessionMinutes: fields['sessionMinutes'] as int,
        shortBreakMinutes: fields['shortBreakMinutes'] as int,
        longBreakMinutes: fields['longBreakMinutes'] as int,
        sessionsBeforeLongBreak: fields['sessionsBeforeLongBreak'] as int,
        autoStartBreaks: fields['autoStartBreaks'] as bool,
        autoStartSessions: fields['autoStartSessions'] as bool,
        soundEnabled: fields['soundEnabled'] as bool,
      );
    } catch (_) {
      throw const FormatException('Invalid focus settings.');
    }
  }

  static AppSettings fromFields(Map<String, Object?> fields) => AppSettings(
    displayName: fields['displayName'] as String? ?? 'Tarteeb user',
    theme: ThemePreference.values.byName(
      fields['theme'] as String? ?? 'system',
    ),
    selectedMode: TaskMode.values.byName(
      fields['lastMode'] as String? ??
          fields['defaultMode'] as String? ??
          'campus',
    ),
    timeZone: fields['timeZone'] as String? ?? 'UTC',
    notificationsEnabled: fields['notificationsEnabled'] as bool? ?? false,
    focus: fields.containsKey('focusSettings')
        ? focusFromFields(fields['focusSettings'])
        : FocusSettings.defaults,
  );
}

/// A patch never carries an owner, default-onboarding choice or credential.
class PreferencesPatch {
  const PreferencesPatch({
    this.displayName,
    this.theme,
    this.mode,
    this.focus,
    this.notificationsEnabled,
    this.timeZone,
  });
  final ThemePreference? theme;
  final String? displayName;
  final TaskMode? mode;
  final FocusSettings? focus;
  final bool? notificationsEnabled;
  final String? timeZone;

  Map<String, Object?> toFields() {
    if (displayName != null) {
      final error = ProfilePreferences.displayNameError(displayName);
      if (error != null) throw FormatException(error);
    }
    if (timeZone != null && !ProfilePreferences.validTimeZone(timeZone!)) {
      throw const FormatException(
        'Enter a valid IANA time zone, such as Africa/Cairo.',
      );
    }
    return {
      'displayName': ?displayName?.trim(),
      'theme': ?theme?.name,
      'lastMode': ?mode?.name,
      if (focus != null)
        'focusSettings': ProfilePreferences.focusFields(focus!),
      'notificationsEnabled': ?notificationsEnabled,
      'timeZone': ?timeZone,
    };
  }
}
