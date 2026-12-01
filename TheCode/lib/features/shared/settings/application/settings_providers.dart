import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/app_settings.dart';
import '../domain/settings_repository.dart';
import '../domain/profile_preferences.dart';
import '../domain/account_settings_repository.dart';
import 'account_settings_view_model.dart';

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => throw StateError(
    'Configure SettingsRepository at the app composition root.',
  ),
);

final themePreferenceProvider = FutureProvider<ThemePreference>((ref) async {
  final account = ref.watch(accountSettingsViewModelProvider);
  if (account != null) {
    ref.watch(accountSettingsStateProvider);
    return account.state.settings.theme;
  }
  return (await ref.watch(settingsRepositoryProvider).read()).theme;
}, retry: (retryCount, error) => null);

final focusSettingsProvider = FutureProvider<FocusSettings>((ref) async {
  final account = ref.watch(accountSettingsViewModelProvider);
  if (account != null) {
    ref.watch(accountSettingsStateProvider);
    return account.state.settings.focus;
  }
  return (await ref.watch(settingsRepositoryProvider).read()).focus;
}, retry: (retryCount, error) => null);

final settingsActionsProvider = Provider(SettingsActions.new);

class SettingsActions {
  SettingsActions(this._ref);
  final Ref _ref;

  Future<void> setTheme(ThemePreference theme) async {
    final account = _ref.read(accountSettingsViewModelProvider);
    if (account != null) {
      if (!await account.save(PreferencesPatch(theme: theme))) {
        throw const PreferencesFailure('Preferences were not saved.');
      }
      return;
    }
    await _ref.read(settingsRepositoryProvider).setTheme(theme);
    if (_ref.mounted) _ref.invalidate(themePreferenceProvider);
  }

  Future<void> setFocus(FocusSettings settings) async {
    final account = _ref.read(accountSettingsViewModelProvider);
    if (account != null) {
      if (!await account.save(PreferencesPatch(focus: settings))) {
        throw const PreferencesFailure('Preferences were not saved.');
      }
      return;
    }
    await _ref.read(settingsRepositoryProvider).setFocus(settings);
    if (_ref.mounted) _ref.invalidate(focusSettingsProvider);
  }
}
