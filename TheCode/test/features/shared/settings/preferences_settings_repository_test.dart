import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tarteeb/app/routing/navigation_store.dart';
import 'package:tarteeb/features/shared/settings/application/settings_providers.dart';
import 'package:tarteeb/features/shared/settings/data/preferences_settings_repository.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/navigation.dart';

class StorageFailures {
  bool failRead = false;
  bool failWrite = false;
}

class FailingPreferences extends SharedPreferencesAsync {
  final failures = StorageFailures();
  set failRead(bool value) => failures.failRead = value;
  set failWrite(bool value) => failures.failWrite = value;

  @override
  Future<Map<String, Object?>> getAll({Set<String>? allowList}) async {
    if (failures.failRead) throw StateError('Synthetic read failure');
    return super.getAll(allowList: allowList);
  }

  @override
  Future<void> setString(String key, String value) async {
    if (failures.failWrite) throw StateError('Synthetic write failure');
    await super.setString(key, value);
  }
}

void main() {
  setUp(mockNavigationPreferences);
  PreferencesSettingsRepository repository([String namespace = 'test']) =>
      PreferencesSettingsRepository(namespace: namespace);
  const themeKey = 'tarteeb.test.settings.v1.theme';
  const modeKey = 'tarteeb.test.settings.v1.mode';
  const focusKey = 'tarteeb.test.settings.v1.focus';
  const navigationKey = 'tarteeb.test.navigation.v1';

  test('absent preferences return defaults without writing any keys', () async {
    final settings = await repository().read();
    expect(settings.theme, ThemePreference.system);
    expect(settings.selectedMode, TaskMode.campus);
    expect(settings.focus.sessionMinutes, 25);
    expect(settings.focus.shortBreakMinutes, 5);
    expect(settings.focus.longBreakMinutes, 15);
    expect(settings.focus.sessionsBeforeLongBreak, 4);
    expect(settings.focus.autoStartBreaks, isFalse);
    expect(settings.focus.autoStartSessions, isFalse);
    expect(settings.focus.soundEnabled, isTrue);
    expect(await SharedPreferencesAsync().getAll(), isEmpty);
  });

  test(
    'all enum values survive a new repository and use stable string names',
    () async {
      for (final theme in ThemePreference.values) {
        for (final mode in TaskMode.values) {
          final writer = repository();
          await writer.setTheme(theme);
          await writer.setSelectedMode(mode);
          final restored = await repository().read();
          expect(restored.theme, theme);
          expect(restored.selectedMode, mode);
          expect(
            await SharedPreferencesAsync().getString(themeKey),
            theme.name,
          );
          expect(await SharedPreferencesAsync().getString(modeKey), mode.name);
        }
      }
    },
  );

  test('focus preferences round trip through a fresh adapter', () async {
    await repository().setFocus(
      FocusSettings(
        sessionMinutes: 50,
        shortBreakMinutes: 10,
        longBreakMinutes: 30,
        sessionsBeforeLongBreak: 3,
        autoStartBreaks: true,
        autoStartSessions: true,
        soundEnabled: false,
      ),
    );
    final restored = (await repository().read()).focus;
    expect(restored.sessionMinutes, 50);
    expect(restored.shortBreakMinutes, 10);
    expect(restored.longBreakMinutes, 30);
    expect(restored.sessionsBeforeLongBreak, 3);
    expect(restored.autoStartBreaks, isTrue);
    expect(restored.autoStartSessions, isTrue);
    expect(restored.soundEnabled, isFalse);
  });

  test(
    'unknown enum names and wrong platform types fall back independently',
    () async {
      final prefs = SharedPreferencesAsync();
      await prefs.setInt(themeKey, 2);
      await prefs.setString(modeKey, 'administrator');
      await repository().setFocus(FocusSettings(sessionMinutes: 45));
      var restored = await repository().read();
      expect(restored.theme, ThemePreference.system);
      expect(restored.selectedMode, TaskMode.campus);
      expect(restored.focus.sessionMinutes, 45);
      await prefs.setString(themeKey, 'DARK');
      await prefs.setBool(modeKey, true);
      restored = await repository().read();
      expect(restored.theme, ThemePreference.system);
      expect(restored.selectedMode, TaskMode.campus);
    },
  );

  for (final malformed in ['{broken', '[]', 'null', '42', '"text"']) {
    test('malformed focus payload $malformed uses defaults', () async {
      await SharedPreferencesAsync().setString(focusKey, malformed);
      await repository().setTheme(ThemePreference.dark);
      final restored = await repository().read();
      expect(restored.theme, ThemePreference.dark);
      expect(restored.focus.sessionMinutes, 25);
    });
  }

  test(
    'wrong focus platform type and individual bad fields recover safely',
    () async {
      final prefs = SharedPreferencesAsync();
      await prefs.setBool(focusKey, false);
      expect((await repository().read()).focus.sessionMinutes, 25);
      await prefs.setString(
        focusKey,
        jsonEncode({
          'sessionMinutes': 45,
          'shortBreakMinutes': -5,
          'longBreakMinutes': 61,
          'sessionsBeforeLongBreak': 2.5,
          'autoStartBreaks': 'true',
          'autoStartSessions': true,
          'soundEnabled': 0,
          'token': 'fictional-ignored',
        }),
      );
      final restored = (await repository().read()).focus;
      expect(restored.sessionMinutes, 45);
      expect(restored.shortBreakMinutes, 5);
      expect(restored.longBreakMinutes, 15);
      expect(restored.sessionsBeforeLongBreak, 4);
      expect(restored.autoStartBreaks, isFalse);
      expect(restored.autoStartSessions, isTrue);
      expect(restored.soundEnabled, isTrue);
      await repository().setFocus(restored);
      expect(await prefs.getString(focusKey), isNot(contains('token')));
    },
  );

  test(
    'invalid focus durations fail at runtime and inclusive bounds are valid',
    () {
      for (final create in <FocusSettings Function()>[
        () => FocusSettings(sessionMinutes: 0),
        () => FocusSettings(sessionMinutes: 181),
        () => FocusSettings(shortBreakMinutes: 0),
        () => FocusSettings(shortBreakMinutes: 61),
        () => FocusSettings(longBreakMinutes: 0),
        () => FocusSettings(longBreakMinutes: 61),
        () => FocusSettings(sessionsBeforeLongBreak: 0),
        () => FocusSettings(sessionsBeforeLongBreak: 13),
      ]) {
        expect(create, throwsRangeError);
      }
      expect(
        FocusSettings(
          sessionMinutes: 1,
          shortBreakMinutes: 1,
          longBreakMinutes: 1,
          sessionsBeforeLongBreak: 1,
        ).sessionMinutes,
        1,
      );
      expect(
        FocusSettings(
          sessionMinutes: 180,
          shortBreakMinutes: 60,
          longBreakMinutes: 60,
          sessionsBeforeLongBreak: 12,
        ).sessionMinutes,
        180,
      );
    },
  );

  test(
    'rapid independent updates preserve other settings and last mode wins',
    () async {
      final store = repository();
      await Future.wait([
        store.setSelectedMode(TaskMode.personal),
        store.setTheme(ThemePreference.dark),
        store.setFocus(FocusSettings(sessionMinutes: 40)),
        store.setSelectedMode(TaskMode.campus),
        store.setSelectedMode(TaskMode.personal),
      ]);
      final restored = await repository().read();
      expect(restored.selectedMode, TaskMode.personal);
      expect(restored.theme, ThemePreference.dark);
      expect(restored.focus.sessionMinutes, 40);
    },
  );

  test('development and production are isolated; only allowlisted fields are written', () async {
    final prefs = SharedPreferencesAsync();
    await prefs.setString('unrelated.preference', 'keep');
    final dev = repository('development');
    await dev.setTheme(ThemePreference.dark);
    await dev.setSelectedMode(TaskMode.personal);
    await dev.setFocus(FocusSettings());
    final prod = await repository('production').read();
    expect(prod.theme, ThemePreference.system);
    expect(prod.selectedMode, TaskMode.campus);
    final stored = await prefs.getAll();
    expect(stored.keys.toSet(), {
      'unrelated.preference',
      'tarteeb.development.settings.v1.theme',
      'tarteeb.development.settings.v1.mode',
      'tarteeb.development.settings.v1.focus',
    });
    expect(
      jsonDecode(stored['tarteeb.development.settings.v1.focus']! as String)
          .keys
          .toSet(),
      {
        'sessionMinutes',
        'shortBreakMinutes',
        'longBreakMinutes',
        'sessionsBeforeLongBreak',
        'autoStartBreaks',
        'autoStartSessions',
        'soundEnabled',
      },
    );
    expect(stored['unrelated.preference'], 'keep');
    expect(() => repository('../production'), throwsArgumentError);
  });

  test(
    'legacy mode survives upgrade; explicit mode overrides stale routes',
    () async {
      final prefs = SharedPreferencesAsync();
      await prefs.setString(
        navigationKey,
        jsonEncode({'onboarded': true, 'location': '/personal/tasks'}),
      );
      expect((await repository().read()).selectedMode, TaskMode.personal);
      final navigation = PreferencesNavigationStore(
        namespace: 'test',
        settings: repository(),
      );
      expect((await navigation.read()).location, '/personal/tasks');
      await repository().setSelectedMode(TaskMode.campus);
      expect((await navigation.read()).location, '/campus');
      expect((await navigation.read()).onboarded, isTrue);
      await prefs.setString(modeKey, 'corrupt');
      expect((await repository().read()).selectedMode, TaskMode.campus);
    },
  );

  test(
    'navigation handles wrong types and strips URL parameters before storage',
    () async {
      final prefs = SharedPreferencesAsync();
      final navigation = PreferencesNavigationStore(namespace: 'test');
      await prefs.setInt(navigationKey, 9);
      expect((await navigation.read()).onboarded, isFalse);
      await navigation.write(
        const NavigationSnapshot(
          onboarded: true,
          location: '/personal?token=fictional-secret#fragment',
        ),
      );
      expect((await repository().read()).selectedMode, TaskMode.personal);
      expect(await prefs.getString(navigationKey), isNot(contains('token')));
      expect((await navigation.read()).location, '/personal');
      await prefs.remove(modeKey);
      await prefs.setString(
        navigationKey,
        jsonEncode({'location': 'https://example.com/personal'}),
      );
      expect((await repository().read()).selectedMode, TaskMode.campus);
    },
  );

  test(
    'platform errors propagate and a failed write does not poison the queue',
    () async {
      final prefs = FailingPreferences();
      final store = PreferencesSettingsRepository(
        namespace: 'test',
        preferences: prefs,
      );
      prefs.failRead = true;
      await expectLater(store.read(), throwsStateError);
      prefs.failRead = false;
      prefs.failWrite = true;
      await expectLater(store.setTheme(ThemePreference.dark), throwsStateError);
      expect((await store.read()).theme, ThemePreference.system);
      prefs.failWrite = false;
      await store.setTheme(ThemePreference.light);
      expect((await store.read()).theme, ThemePreference.light);
    },
  );

  test(
    'settings actions refresh providers only after a successful save',
    () async {
      final prefs = FailingPreferences();
      final store = PreferencesSettingsRepository(
        namespace: 'test',
        preferences: prefs,
      );
      final container = ProviderContainer(
        overrides: [settingsRepositoryProvider.overrideWithValue(store)],
      );
      addTearDown(container.dispose);
      expect(
        await container.read(themePreferenceProvider.future),
        ThemePreference.system,
      );
      final actions = container.read(settingsActionsProvider);
      await actions.setTheme(ThemePreference.dark);
      expect(
        await container.read(themePreferenceProvider.future),
        ThemePreference.dark,
      );
      prefs.failWrite = true;
      await expectLater(
        actions.setTheme(ThemePreference.light),
        throwsStateError,
      );
      expect(
        await container.read(themePreferenceProvider.future),
        ThemePreference.dark,
      );
      prefs.failWrite = false;
      await actions.setFocus(FocusSettings(sessionMinutes: 35));
      expect(
        (await container.read(focusSettingsProvider.future)).sessionMinutes,
        35,
      );
    },
  );
}
