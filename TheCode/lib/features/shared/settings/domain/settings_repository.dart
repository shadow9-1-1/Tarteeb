import '../../tasks/domain/task_mode.dart';
import 'app_settings.dart';

/// Typed, non-sensitive preferences. No arbitrary keys, payloads or credentials.
abstract interface class SettingsRepository {
  Future<AppSettings> read();
  Future<void> setTheme(ThemePreference theme);
  Future<void> setSelectedMode(TaskMode mode);
  Future<void> setFocus(FocusSettings settings);
}
