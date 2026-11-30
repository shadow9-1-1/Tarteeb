import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tarteeb/app/routing/navigation_store.dart';
import 'package:tarteeb/features/shared/settings/data/preferences_settings_repository.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

// Use --no-uninstall in both phases. Run SETTINGS_TEST_PHASE=write, terminate
// the app, then run with read. Flutter otherwise removes preferences at teardown.
// Only the isolated test namespace is touched; no Firebase or credentials needed.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const phase = String.fromEnvironment('SETTINGS_TEST_PHASE');
  const namespace = 'settings-restart-test';
  const keys = {
    'tarteeb.$namespace.settings.v1.theme',
    'tarteeb.$namespace.settings.v1.mode',
    'tarteeb.$namespace.settings.v1.focus',
    'tarteeb.$namespace.navigation.v1',
  };

  testWidgets('native settings persist across processes ($phase)', (
    tester,
  ) async {
    expect(
      phase,
      anyOf('write', 'read'),
      reason: 'Set SETTINGS_TEST_PHASE to write or read.',
    );
    final prefs = SharedPreferencesAsync();
    final repository = PreferencesSettingsRepository(namespace: namespace);
    final navigation = PreferencesNavigationStore(
      namespace: namespace,
      settings: repository,
    );
    if (phase == 'write') {
      await prefs.clear(allowList: keys);
      await navigation.write(
        const NavigationSnapshot(onboarded: true, location: '/personal'),
      );
      await repository.setTheme(ThemePreference.dark);
      await repository.setFocus(
        FocusSettings(sessionMinutes: 45, soundEnabled: false),
      );
    }
    final restored = await repository.read();
    expect(restored.selectedMode, TaskMode.personal);
    expect(restored.theme, ThemePreference.dark);
    expect(restored.focus.sessionMinutes, 45);
    expect(restored.focus.soundEnabled, isFalse);
    expect((await navigation.read()).location, '/personal');
    expect((await navigation.read()).onboarded, isTrue);
    if (phase == 'read') await prefs.clear(allowList: keys);
  });
}
