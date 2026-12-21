import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tarteeb/features/shared/settings/application/account_settings_view_model.dart';
import 'package:tarteeb/features/shared/settings/data/preferences_account_settings_cache.dart';
import 'package:tarteeb/features/shared/settings/domain/account_settings_repository.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/settings/domain/profile_preferences.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/account_settings_repository.dart';
import '../../../support/navigation.dart';

class _UnavailableCache implements AccountSettingsCache {
  @override
  Future<void> clear(String owner) async => throw StateError('clear');
  @override
  Future<AppSettings?> read(String owner) async => throw StateError('read');
  @override
  Future<void> write(String owner, AppSettings settings) async =>
      throw StateError('write');
}

void main() {
  setUp(mockNavigationPreferences);
  PreferencesAccountSettingsCache cache([String namespace = 'test']) =>
      PreferencesAccountSettingsCache(namespace: namespace);
  final settings = AppSettings(
    displayName: 'Private name',
    theme: ThemePreference.dark,
    selectedMode: TaskMode.personal,
    focus: FocusSettings(sessionMinutes: 45, soundEnabled: false),
    timeZone: 'Africa/Cairo',
    notificationsEnabled: true,
  );

  test('one allowlisted snapshot survives recreation and isolates owners and builds', () async {
    await cache().write('alice', settings);
    final values = await SharedPreferencesAsync().getAll();
    final fields = jsonDecode(values.values.single as String);
    expect(fields, {
      'theme': 'dark',
      'lastMode': 'personal',
      'notificationsEnabled': true,
      'timeZone': 'Africa/Cairo',
      'focusSettings': ProfilePreferences.focusFields(settings.focus),
    });
    expect(await cache().read('bob'), isNull);
    expect(await cache('other').read('alice'), isNull);
    await cache().write('bob', const AppSettings());
    final restored = (await cache().read('alice'))!;
    expect(restored.displayName, isNot('Private name'));
    expect(restored.theme, settings.theme);
    expect(restored.selectedMode, settings.selectedMode);
    expect(restored.timeZone, settings.timeZone);
    expect(restored.notificationsEnabled, isTrue);
    expect(
      ProfilePreferences.focusFields(restored.focus),
      ProfilePreferences.focusFields(settings.focus),
    );
    await expectLater(cache().write('', settings), throwsFormatException);
    await expectLater(cache().read('bad/id'), throwsFormatException);
  });

  test(
    'wrong types, partial, unknown and invalid data are cache misses',
    () async {
      final prefs = SharedPreferencesAsync();
      await cache().write('alice', settings);
      final key = (await prefs.getAll()).keys.single;
      final fields = jsonDecode((await prefs.getString(key))!) as Map;
      await prefs.setBool(key, false);
      expect(await cache().read('alice'), isNull);
      for (final value in [
        '{',
        '[]',
        '{}',
        jsonEncode({...fields, 'theme': 'unknown'}),
        jsonEncode({...fields, 'lastMode': 'both'}),
        jsonEncode({...fields, 'notificationsEnabled': 1}),
        jsonEncode({...fields, 'timeZone': 'Not/AZone'}),
        jsonEncode({...fields, 'displayName': 'Unexpected'}),
        jsonEncode({...fields, 'focusSettings': {}}),
        jsonEncode({
          ...fields,
          'focusSettings': {
            ...ProfilePreferences.focusFields(settings.focus),
            'sessionMinutes': 0,
          },
        }),
      ]) {
        await prefs.setString(key, value);
        expect(await cache().read('alice'), isNull, reason: value);
      }
    },
  );

  late MemoryAccountSettingsRepository repository;
  setUp(() {
    repository = MemoryAccountSettingsRepository()..owner = 'alice';
    addTearDown(repository.sessions.close);
  });
  AccountSettingsViewModel model([AccountSettingsCache? storage]) {
    final model = AccountSettingsViewModel(
      repository,
      cache: storage ?? cache(),
    );
    addTearDown(model.dispose);
    return model;
  }

  test(
    'only confirmed reads and merged saves replace the startup snapshot',
    () async {
      repository.profiles['alice'] = {
        'theme': 'dark',
        'timeZone': 'Asia/Tokyo',
      };
      final first = model();
      await first.restore();
      expect((await cache().read('alice'))!.theme, ThemePreference.dark);
      expect(await first.selectMode(TaskMode.personal), isTrue);
      expect(await first.save(PreferencesPatch(focus: settings.focus)), isTrue);
      repository.failWrite = true;
      expect(
        await first.save(const PreferencesPatch(theme: ThemePreference.light)),
        isFalse,
      );
      final restored = (await cache().read('alice'))!;
      expect(restored.theme, ThemePreference.dark);
      expect(restored.selectedMode, TaskMode.personal);
      expect(restored.focus.sessionMinutes, 45);
      expect(restored.timeZone, 'Asia/Tokyo');
    },
  );

  test('refresh failure keeps local values, retry refreshes without replaying writes', () async {
    await cache().write('alice', settings);
    repository.failRead = true;
    final account = model();
    await account.restore();
    expect(account.state.status, AccountSettingsStatus.refreshFailed);
    expect(account.state.settings.theme, ThemePreference.dark);
    expect(await account.selectMode(TaskMode.campus), isFalse);
    expect(
      await account.save(const PreferencesPatch(displayName: 'Draft')),
      isFalse,
    );
    repository.failRead = false;
    await account.restore();
    expect(account.state.confirmed, isTrue);
    expect(repository.writes, 0);
    expect((await cache().read('alice'))!.theme, ThemePreference.system);
  });

  test('owner change discards pending local and remote results', () async {
    await cache().write('alice', settings);
    final account = model();
    final localPending = account.restore();
    repository.changeOwner('bob');
    await localPending;
    expect(account.state.status, AccountSettingsStatus.waiting);
    expect(repository.reads, 0);
    repository.changeOwner('alice');
    repository.readGate = Completer<void>();
    final remotePending = account.restore();
    await Future<void>.delayed(Duration.zero);
    expect(account.state.fromCache, isTrue);
    expect(account.state.settings.theme, ThemePreference.dark);
    expect(repository.reads, 1);
    repository.changeOwner(null);
    expect(account.state.settings.theme, ThemePreference.system);
    repository.changeOwner('bob');
    repository.readGate!.complete();
    await remotePending;
    expect(await cache().read('bob'), isNull);
    expect(account.state.ready, isFalse);
    expect((await cache().read('alice'))!.theme, ThemePreference.dark);
  });

  test(
    'unavailable storage cannot turn a profile success into a failed save',
    () async {
      final account = model(_UnavailableCache());
      await account.restore();
      expect(account.state.confirmed, isTrue);
      expect(account.state.cacheWriteFailed, isTrue);
      expect(await account.selectMode(TaskMode.personal), isTrue);
      expect(account.state.saved, isTrue);
      expect(account.state.cacheWriteFailed, isTrue);
      expect(repository.writes, 1);
    },
  );
}
