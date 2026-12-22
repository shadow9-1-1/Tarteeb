import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tarteeb/core/l10n/arabic_messages.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';
import 'package:tarteeb/features/shared/settings/application/language_view_model.dart';
import 'package:tarteeb/features/shared/settings/data/preferences_language_repository.dart';
import 'package:tarteeb/features/shared/settings/domain/language_repository.dart';

import '../../../support/navigation.dart';
import '../../../support/registration_backend.dart';

class _Store implements LanguageRepository {
  final first = Completer<AppLanguage>();
  final save = Completer<void>();
  int writes = 0;
  bool failRead = false;

  @override
  Future<AppLanguage> read(String? owner) async {
    if (failRead) throw StateError('unavailable');
    return owner == 'alice' ? first.future : AppLanguage.en;
  }

  @override
  Future<void> write(String? owner, AppLanguage language) {
    writes++;
    return writes == 1 ? save.future : Future.value();
  }

  @override
  Future<void> clear(String owner) async {}
}

void main() {
  setUp(mockNavigationPreferences);

  test('all Arabic messages preserve interpolation arguments', () {
    final slot = RegExp(r'\{\d+\}');
    List<String> slots(String value) =>
        slot.allMatches(value).map((match) => match[0]!).toList()..sort();
    for (final entry in arabicMessages.entries) {
      expect(entry.value.trim(), isNotEmpty, reason: entry.key);
      expect(slots(entry.value), slots(entry.key), reason: entry.key);
    }
  });

  test(
    'isolates public, app and owner choices and handles corrupt values',
    () async {
      final settings = SharedPreferencesAsync();
      final repository = PreferencesLanguageRepository('development');
      expect(await repository.read(null), AppLanguage.system);
      await repository.write(null, AppLanguage.en);
      await repository.write('alice', AppLanguage.ar);
      expect(
        await PreferencesLanguageRepository('development').read('alice'),
        AppLanguage.ar,
      );
      expect(await repository.read('bob'), AppLanguage.en);
      expect(await repository.read(null), AppLanguage.en);
      expect(
        await PreferencesLanguageRepository('production').read('alice'),
        AppLanguage.system,
      );
      await repository.clear('alice');
      expect(await repository.read('alice'), AppLanguage.en);
      await settings.setString(
        'tarteeb.development.language.v1.public',
        'unsupported',
      );
      expect(await repository.read(null), AppLanguage.system);
      await settings.setInt('tarteeb.development.language.v1.public', 1);
      expect(await repository.read(null), AppLanguage.system);
      await expectLater(repository.read('a/b'), throwsFormatException);
    },
  );

  test('late reads and writes cannot change another login', () async {
    final backend = MemoryRegistrationBackend()
      ..owner = 'alice'
      ..profiles.addAll(['alice', 'bob']);
    final accounts = AccountRegistrationRepository(backend);
    addTearDown(accounts.dispose);
    await accounts.restoreSession();
    final store = _Store();
    final model = LanguageViewModel(store, accounts);
    addTearDown(model.dispose);
    backend.changeOwner('bob');
    await accounts.restoreSession();
    await Future<void>.delayed(Duration.zero);
    store.first.complete(AppLanguage.ar);
    await Future<void>.delayed(Duration.zero);
    expect(model.state.language, AppLanguage.en);
    final saving = model.select(AppLanguage.ar);
    await model.select(AppLanguage.system);
    expect(store.writes, 1);
    expect(model.state.status, LanguageStatus.saving);
    await accounts.signOut();
    store.save.complete();
    await saving;
    await Future<void>.delayed(Duration.zero);
    expect(model.state.language, AppLanguage.en);
    expect(model.state.status, LanguageStatus.ready);
  });

  test('failed restore permits a fresh choice', () async {
    final store = _Store()..failRead = true;
    final model = LanguageViewModel(store, null);
    addTearDown(model.dispose);
    await Future<void>.delayed(Duration.zero);
    expect(model.state.status, LanguageStatus.readFailed);
    expect(model.state.language, AppLanguage.system);
    store.save.complete();
    await model.select(AppLanguage.ar);
    expect(model.state.status, LanguageStatus.ready);
    expect(model.state.language, AppLanguage.ar);
  });

  test('save failure keeps last language and permits manual retry', () async {
    final store = _Store();
    final model = LanguageViewModel(store, null);
    addTearDown(model.dispose);
    await Future<void>.delayed(Duration.zero);
    final saving = model.select(AppLanguage.ar);
    store.save.completeError(StateError('private detail'));
    await saving;
    expect(model.state.language, AppLanguage.en);
    expect(model.state.status, LanguageStatus.writeFailed);
    await model.select(AppLanguage.ar);
    expect(store.writes, 2);
    expect(model.state.status, LanguageStatus.ready);
    expect(model.state.language, AppLanguage.ar);
  });
}
