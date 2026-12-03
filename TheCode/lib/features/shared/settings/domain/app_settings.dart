import '../../tasks/domain/task_mode.dart';

enum ThemePreference { system, light, dark }

/// Profile and presentation preferences. Credentials and timer records live elsewhere.
class AppSettings {
  const AppSettings({
    this.displayName = 'Tarteeb user',
    this.theme = ThemePreference.system,
    this.selectedMode = TaskMode.campus,
    this.focus = FocusSettings.defaults,
    this.notificationsEnabled = false,
    this.timeZone = 'UTC',
  });

  final ThemePreference theme;
  final String displayName;
  final TaskMode selectedMode;
  final FocusSettings focus;
  final bool notificationsEnabled;
  final String timeZone;
}

class FocusSettings {
  factory FocusSettings({
    int sessionMinutes = 25,
    int shortBreakMinutes = 5,
    int longBreakMinutes = 15,
    int sessionsBeforeLongBreak = 4,
    bool autoStartBreaks = false,
    bool autoStartSessions = false,
    bool soundEnabled = true,
  }) {
    RangeError.checkValueInInterval(sessionMinutes, 1, 180, 'sessionMinutes');
    RangeError.checkValueInInterval(
      shortBreakMinutes,
      1,
      60,
      'shortBreakMinutes',
    );
    RangeError.checkValueInInterval(
      longBreakMinutes,
      1,
      60,
      'longBreakMinutes',
    );
    RangeError.checkValueInInterval(
      sessionsBeforeLongBreak,
      1,
      12,
      'sessionsBeforeLongBreak',
    );
    return FocusSettings._(
      sessionMinutes,
      shortBreakMinutes,
      longBreakMinutes,
      sessionsBeforeLongBreak,
      autoStartBreaks,
      autoStartSessions,
      soundEnabled,
    );
  }

  const FocusSettings._(
    this.sessionMinutes,
    this.shortBreakMinutes,
    this.longBreakMinutes,
    this.sessionsBeforeLongBreak,
    this.autoStartBreaks,
    this.autoStartSessions,
    this.soundEnabled,
  );

  static const defaults = FocusSettings._(25, 5, 15, 4, false, false, true);
  final int sessionMinutes;
  final int shortBreakMinutes;
  final int longBreakMinutes;
  final int sessionsBeforeLongBreak;
  final bool autoStartBreaks;
  final bool autoStartSessions;
  final bool soundEnabled;
}
