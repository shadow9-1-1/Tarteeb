import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/settings/application/account_settings_view_model.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/settings/domain/profile_preferences.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/account_settings_repository.dart';

void main() {
  late MemoryAccountSettingsRepository repository;
  late AccountSettingsViewModel model;
  setUp(() {
    repository = MemoryAccountSettingsRepository();
    model = AccountSettingsViewModel(repository);
  });
  tearDown(() async {
    model.dispose();
    await repository.sessions.close();
  });
  Future<void> ready() async {
    repository.changeOwner('alice');
    await model.restore();
  }

  test('profile edits validate, normalize and restore together with account preferences', () async {
    repository.profiles['alice'] = {
      'displayName': 'Alice',
      'defaultMode': 'personal',
    };
    repository.profiles['bob'] = {'displayName': 'Bob', 'theme': 'light'};
    await ready();
    for (final name in ['', ' \t\n ', 'x' * 81]) {
      expect(await model.save(PreferencesPatch(displayName: name)), isFalse);
    }
    expect(repository.writes, 0);
    expect(model.state.settings.displayName, 'Alice');
    expect(
      await model.save(
        const PreferencesPatch(
          displayName: '  آية Smith  ',
          theme: ThemePreference.dark,
          notificationsEnabled: true,
        ),
      ),
      isTrue,
    );
    expect(model.state.settings.displayName, 'آية Smith');
    expect(repository.profiles['alice']!['defaultMode'], 'personal');
    await model.save(const PreferencesPatch(mode: TaskMode.campus));
    final restored = AccountSettingsViewModel(repository);
    addTearDown(restored.dispose);
    await restored.restore();
    expect(restored.state.settings.displayName, 'آية Smith');
    expect(restored.state.settings.theme, ThemePreference.dark);
    expect(restored.state.settings.notificationsEnabled, isTrue);
    repository.changeOwner('bob');
    await model.restore();
    expect(model.state.settings.displayName, 'Bob');
    expect(model.state.settings.theme, ThemePreference.light);
    expect(model.state.settings.notificationsEnabled, isFalse);
  });

  test('late profile edits cannot leak into another owner and failure keeps confirmed name', () async {
    repository.profiles['alice'] = {'displayName': 'Alice'};
    await ready();
    repository.failWrite = true;
    expect(
      await model.save(const PreferencesPatch(displayName: 'Draft')),
      isFalse,
    );
    expect(model.state.settings.displayName, 'Alice');
    repository.failWrite = false;
    repository.writeGate = Completer<void>();
    final pending = model.save(
      const PreferencesPatch(displayName: 'Late name'),
    );
    repository.changeOwner('bob');
    await model.restore();
    repository.writeGate!.complete();
    expect(await pending, isFalse);
    expect(repository.profiles['alice']!['displayName'], 'Alice');
    expect(model.state.settings.displayName, 'Tarteeb user');
    expect(repository.profiles['bob'], isNull);
  });

  test(
    'display name patch respects the schema limit and omits identity fields',
    () {
      expect(
        PreferencesPatch(displayName: 'x' * 80).toFields()['displayName'],
        'x' * 80,
      );
      expect(const PreferencesPatch(displayName: ' Alice ').toFields(), {
        'displayName': 'Alice',
      });
      expect(const PreferencesPatch(theme: ThemePreference.system).toFields(), {
        'theme': 'system',
      });
    },
  );

  test('signed-out state never reads or writes and onboarding triggers restoration explicitly', () async {
    await model.restore();
    expect(repository.reads, 0);
    expect(
      await model.save(const PreferencesPatch(theme: ThemePreference.dark)),
      isFalse,
    );
    repository.changeOwner('alice');
    expect(model.state.status, AccountSettingsStatus.waiting);
    expect(repository.reads, 0);
    await model.restore();
    expect(model.state.ready, isTrue);
  });
  test('defaults and initial mode safely fill missing preferences; last selection wins', () async {
    repository.profiles['alice'] = {'defaultMode': 'personal'};
    await ready();
    expect(model.state.settings.selectedMode, TaskMode.personal);
    expect(model.state.settings.theme, ThemePreference.system);
    expect(model.state.settings.timeZone, 'UTC');
    expect(model.state.settings.notificationsEnabled, isFalse);
    expect(model.state.settings.focus.sessionMinutes, 25);
    await model.save(const PreferencesPatch(mode: TaskMode.campus));
    expect(repository.profiles['alice']!['defaultMode'], 'personal');
    expect(repository.profiles['alice']!['lastMode'], 'campus');
    final restored = AccountSettingsViewModel(repository);
    addTearDown(restored.dispose);
    await restored.restore();
    expect(restored.state.settings.selectedMode, TaskMode.campus);
  });
  test('all preferences survive a fresh model and patches preserve unrelated fields', () async {
    repository.profiles['alice'] = {
      'defaultMode': 'personal',
      'displayName': 'Private Alice',
    };
    await ready();
    await model.save(
      PreferencesPatch(
        theme: ThemePreference.dark,
        timeZone: 'Africa/Cairo',
        notificationsEnabled: true,
        focus: FocusSettings(
          sessionMinutes: 45,
          shortBreakMinutes: 7,
          longBreakMinutes: 20,
          sessionsBeforeLongBreak: 3,
          autoStartBreaks: true,
          autoStartSessions: true,
          soundEnabled: false,
        ),
      ),
    );
    await model.save(const PreferencesPatch(mode: TaskMode.campus));
    final restored = AccountSettingsViewModel(repository);
    addTearDown(restored.dispose);
    await restored.restore();
    final settings = restored.state.settings;
    expect(settings.theme, ThemePreference.dark);
    expect(settings.timeZone, 'Africa/Cairo');
    expect(settings.notificationsEnabled, isTrue);
    expect(ProfilePreferences.focusFields(settings.focus), {
      'sessionMinutes': 45,
      'shortBreakMinutes': 7,
      'longBreakMinutes': 20,
      'sessionsBeforeLongBreak': 3,
      'autoStartBreaks': true,
      'autoStartSessions': true,
      'soundEnabled': false,
    });
    expect(repository.profiles['alice']!['displayName'], 'Private Alice');
  });
  test(
    'load error is retryable and never treated as an empty profile',
    () async {
      repository.failRead = true;
      await ready();
      expect(model.state.status, AccountSettingsStatus.failed);
      expect(model.state.ready, isFalse);
      repository.failRead = false;
      await model.restore();
      expect(model.state.ready, isTrue);
    },
  );
  test(
    'duplicate saves are suppressed and failure retains last confirmed values',
    () async {
      await ready();
      repository.writeGate = Completer<void>();
      repository.failWrite = true;
      final pending = model.save(
        const PreferencesPatch(theme: ThemePreference.dark),
      );
      expect(model.state.saving, isTrue);
      expect(
        await model.save(const PreferencesPatch(theme: ThemePreference.light)),
        isFalse,
      );
      expect(repository.writes, 1);
      expect(model.state.settings.theme, ThemePreference.system);
      repository.writeGate!.complete();
      expect(await pending, isFalse);
      expect(model.state.message, isNot(contains('Synthetic')));
      repository.failWrite = false;
      expect(
        await model.save(const PreferencesPatch(theme: ThemePreference.dark)),
        isTrue,
      );
      expect(model.state.settings.theme, ThemePreference.dark);
    },
  );
  test(
    'uncertain commit retries are idempotent and never automatically replayed',
    () async {
      await ready();
      repository.failWrite = repository.commitBeforeFailure = true;
      await model.save(const PreferencesPatch(theme: ThemePreference.dark));
      expect(repository.writes, 1);
      expect(model.state.saved, isFalse);
      repository.failWrite = false;
      await model.save(const PreferencesPatch(theme: ThemePreference.dark));
      expect(repository.writes, 2);
      expect(model.state.settings.theme, ThemePreference.dark);
    },
  );
  test(
    'logout clears preferences and late writes cannot affect another owner',
    () async {
      await ready();
      repository.writeGate = Completer<void>();
      final pending = model.save(
        const PreferencesPatch(theme: ThemePreference.dark),
      );
      repository.changeOwner(null);
      expect(model.state.settings.theme, ThemePreference.system);
      repository.changeOwner('bob');
      await model.restore();
      repository.writeGate!.complete();
      expect(await pending, isFalse);
      expect(model.state.ready, isTrue);
      expect(model.state.settings.theme, ThemePreference.system);
      expect(repository.profiles['bob'], isNull);
    },
  );
  test('late reads and disposal never publish an old profile', () async {
    repository.readGate = Completer<void>();
    repository.changeOwner('alice');
    final pending = model.restore();
    repository.changeOwner(null);
    repository.readGate!.complete();
    await pending;
    expect(model.state.status, AccountSettingsStatus.signedOut);
    repository.changeOwner('bob');
    repository.readGate = Completer<void>();
    final disposed = model.restore();
    model.dispose();
    repository.readGate!.complete();
    await disposed;
    expect(model.state.status, AccountSettingsStatus.loading);
  });
  test(
    'invalid time zones and focus ranges are rejected before persistence',
    () async {
      await ready();
      expect(
        await model.save(const PreferencesPatch(timeZone: 'Not/AZone')),
        isFalse,
      );
      expect(repository.writes, 0);
      expect(() => FocusSettings(sessionMinutes: 0), throwsRangeError);
      expect(() => FocusSettings(longBreakMinutes: 61), throwsRangeError);
    },
  );
  test('profile decoding fills missing values without filling identity or accepting corruption', () {
    final time = DateTime.utc(2026);
    final profile = UserDocument(
      metadata: DocumentMetadata(
        id: 'alice',
        ownerId: 'alice',
        createdAt: time,
        updatedAt: time,
      ),
      displayName: 'Alice',
      timeZone: 'UTC',
    );
    final fields = DocumentCodecs.users.toFirestore(profile)
      ..remove('theme')
      ..remove('timeZone')
      ..remove('notificationsEnabled')
      ..remove('defaultMode');
    final restored = DocumentCodecs.users.fromFirestore('alice', 'alice', {
      ...fields,
      'focusSettings': {'sessionMinutes': 45},
    });
    final settings = ProfilePreferences.fromFields(restored.fields);
    expect(settings.theme, ThemePreference.system);
    expect(settings.selectedMode, TaskMode.campus);
    expect(settings.timeZone, 'UTC');
    expect(settings.focus.sessionMinutes, 45);
    expect(settings.focus.shortBreakMinutes, 5);
    for (final field in [
      'ownerId',
      'schemaVersion',
      'createdAt',
      'displayName',
    ]) {
      expect(
        () => DocumentCodecs.users.fromFirestore(
          'alice',
          'alice',
          {...fields}..remove(field),
        ),
        throwsFormatException,
      );
    }
    for (final patch in [
      {'lastMode': 'both'},
      {'theme': 'invalid'},
      {
        'focusSettings': {'sessionMinutes': 0},
      },
      {
        'focusSettings': {'privileged': true},
      },
    ]) {
      expect(
        () => DocumentCodecs.users.fromFirestore('alice', 'alice', {
          ...fields,
          ...patch,
        }),
        throwsFormatException,
      );
    }
  });
}
