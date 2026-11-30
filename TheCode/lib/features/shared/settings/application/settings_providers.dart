import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/app_settings.dart';
import '../domain/settings_repository.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => throw StateError(
    'Configure SettingsRepository at the app composition root.',
  ),
);

final themePreferenceProvider = FutureProvider<ThemePreference>(
  (ref) async => (await ref.watch(settingsRepositoryProvider).read()).theme,
  retry: (retryCount, error) => null,
);

final focusSettingsProvider = FutureProvider<FocusSettings>(
  (ref) async => (await ref.watch(settingsRepositoryProvider).read()).focus,
  retry: (retryCount, error) => null,
);

final settingsActionsProvider = Provider(SettingsActions.new);

class SettingsActions {
  SettingsActions(this._ref);
  final Ref _ref;

  Future<void> setTheme(ThemePreference theme) async {
    await _ref.read(settingsRepositoryProvider).setTheme(theme);
    if (_ref.mounted) _ref.invalidate(themePreferenceProvider);
  }

  Future<void> setFocus(FocusSettings settings) async {
    await _ref.read(settingsRepositoryProvider).setFocus(settings);
    if (_ref.mounted) _ref.invalidate(focusSettingsProvider);
  }
}
