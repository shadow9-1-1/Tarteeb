import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/navigation_controller.dart';
import 'package:tarteeb/app/routing/navigation_store.dart';
import 'package:tarteeb/features/shared/settings/application/account_settings_view_model.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

import '../../../support/account_settings_repository.dart';
import '../../../support/navigation.dart';

void main() {
  late MemoryAccountSettingsRepository repository;
  late AccountSettingsViewModel model;
  setUp(() async {
    repository = MemoryAccountSettingsRepository()..owner = 'alice';
    repository.profiles['alice'] = {
      'defaultMode': 'campus',
      'displayName': 'Alice',
      'theme': 'dark',
    };
    model = AccountSettingsViewModel(repository);
    await model.restore();
  });
  tearDown(() async {
    model.dispose();
    await repository.sessions.close();
  });

  test(
    'round trip changes only latest mode and skips confirmed no-ops',
    () async {
      expect(await model.selectMode(TaskMode.campus), isTrue);
      expect(repository.writes, 0);
      expect(await model.selectMode(TaskMode.personal), isTrue);
      expect(repository.ownerId, 'alice');
      expect(await model.selectMode(TaskMode.campus), isTrue);
      expect(repository.ownerId, 'alice');
      expect(repository.writes, 2);
      expect(repository.profiles['alice'], {
        'defaultMode': 'campus',
        'displayName': 'Alice',
        'theme': 'dark',
        'lastMode': 'campus',
      });
    },
  );

  test(
    'pending and uncertain writes retain mode and allow explicit retry',
    () async {
      repository.writeGate = Completer<void>();
      repository.failWrite = true;
      repository.commitBeforeFailure = true;
      final switchMode = model.selectMode(TaskMode.personal);
      expect(model.state.saving, isTrue);
      expect(model.state.settings.selectedMode, TaskMode.campus);
      expect(await model.selectMode(TaskMode.personal), isFalse);
      expect(await model.selectMode(TaskMode.campus), isFalse);
      expect(repository.writes, 1);
      repository.writeGate!.complete();
      expect(await switchMode, isFalse);
      expect(model.state.settings.selectedMode, TaskMode.campus);
      expect(model.state.message, isNotNull);
      expect(repository.profiles['alice']!['lastMode'], 'personal');
      repository.failWrite = false;
      expect(await model.selectMode(TaskMode.campus), isTrue);
      expect(repository.profiles['alice']!['lastMode'], 'campus');
      expect(model.state.message, isNull);
      expect(repository.writes, 2);
    },
  );

  test(
    'account change rejects late completion and isolates next owner',
    () async {
      repository.writeGate = Completer<void>();
      final pending = model.selectMode(TaskMode.personal);
      repository.changeOwner(null);
      expect(await model.selectMode(TaskMode.personal), isFalse);
      repository.changeOwner('bob');
      expect(await model.selectMode(TaskMode.personal), isFalse);
      await model.restore();
      repository.writeGate!.complete();
      expect(await pending, isFalse);
      expect(model.state.settings.selectedMode, TaskMode.campus);
      expect(repository.profiles['bob'], isNull);
      expect(repository.profiles['alice']!['lastMode'], isNull);
    },
  );

  test('navigation rejects switches before initialization, signed out and disposed', () async {
    final auth = TestAuthSession(authenticated: false);
    final navigation = NavigationController(
      auth: auth,
      store: MemoryNavigationStore(const NavigationSnapshot(onboarded: true)),
    );
    expect(await navigation.selectMode(TaskMode.personal), isFalse);
    await navigation.initialize();
    expect(await navigation.selectMode(TaskMode.personal), isFalse);
    await auth.signIn();
    expect(await navigation.selectMode(TaskMode.personal), isTrue);
    navigation.dispose();
    expect(await navigation.selectMode(TaskMode.campus), isFalse);
    auth.dispose();
  });

  test(
    'auth boundary invalidates navigation even before repository notification',
    () async {
      final auth = TestAuthSession();
      final navigation = NavigationController(
        auth: auth,
        store: MemoryNavigationStore(const NavigationSnapshot(onboarded: true)),
        preferences: model,
      );
      addTearDown(navigation.dispose);
      addTearDown(auth.dispose);
      await navigation.initialize();
      repository.writeGate = Completer<void>();
      final pending = navigation.selectMode(TaskMode.personal);
      await auth.signOut();
      await auth.signIn();
      repository.writeGate!.complete();
      expect(await pending, isFalse);
    },
  );
}
