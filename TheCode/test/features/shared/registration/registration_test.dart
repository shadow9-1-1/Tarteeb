import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/registration_composition.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';
import 'package:tarteeb/app/routing/registered_auth_session.dart';
import 'package:tarteeb/features/shared/registration/application/registration_view_model.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';
import 'package:tarteeb/features/shared/registration/domain/registration_repository.dart';

import '../../../support/registration_backend.dart';

void main() {
  late MemoryRegistrationBackend backend;
  late AccountRegistrationRepository repository;
  setUp(() {
    backend = MemoryRegistrationBackend();
    repository = AccountRegistrationRepository(backend);
  });
  tearDown(() async {
    repository.dispose();
    await backend.changes.close();
  });

  test('switching accounts discards transient workspace tasks', () async {
    final container = ProviderContainer(
      overrides: [
        registrationRepositoryProvider.overrideWithValue(repository),
        taskRepositoryProvider.overrideWith(composeSessionTaskRepository),
      ],
    );
    addTearDown(container.dispose);
    await repository.register(email: 'a@example.com', password: 'secret');
    final aliceTasks = container.read(taskRepositoryProvider);
    await aliceTasks.createTask(
      mode: TaskMode.personal,
      title: 'Private Alice task',
    );
    await repository.signOut();
    await repository.register(email: 'b@example.com', password: 'secret');
    final bobTasks = container.read(taskRepositoryProvider);
    expect(bobTasks, isNot(same(aliceTasks)));
    expect(await bobTasks.fetchTasks(TaskMode.personal), isEmpty);
  });

  test('email validation rejects malformed addresses and accepts ordinary addresses', () {
    for (final value in [
      '',
      'abc',
      '@example.com',
      'a@',
      'a b@example.com',
      'a..b@example.com',
      '.a@example.com',
      'a.@example.com',
      'a@-example.com',
      'a@example-.com',
      'a@example..com',
      'a@example',
      'a@@example.com',
    ]) {
      expect(RegistrationValidation.email(value), isNotNull, reason: value);
    }
    for (final value in [
      'user@example.com',
      ' user+tag@sub.example.com ',
      "o'neil@example.org",
    ]) {
      expect(RegistrationValidation.email(value), isNull, reason: value);
    }
  });
  test('password validation rejects blank, short and excessive values without trimming', () {
    for (final value in ['', '      ', '12345', 'x' * 4097]) {
      expect(RegistrationValidation.password(value), isNotNull);
    }
    expect(RegistrationValidation.password('123456'), isNull);
    expect(RegistrationValidation.password(' secret '), isNull);
  });
  test('invalid input never reaches Auth', () async {
    await expectLater(
      repository.register(email: 'broken', password: '123456'),
      throwsA(isA<RegistrationFailure>()),
    );
    await expectLater(
      repository.register(email: 'a@example.com', password: '123'),
      throwsA(isA<RegistrationFailure>()),
    );
    expect(backend.emails, isEmpty);
  });
  test(
    'normalizes email only and gates access until profile acknowledgement',
    () async {
      backend.profileGate = Completer<void>();
      final session = RegisteredAuthSession(repository);
      addTearDown(session.dispose);
      final registration = repository.register(
        email: ' a@example.com ',
        password: ' secret ',
      );
      await Future<void>.delayed(Duration.zero);
      expect(session.isAuthenticated, isFalse);
      expect(repository.needsProfile, isTrue);
      backend.profileGate!.complete();
      await registration;
      expect(backend.emails, ['a@example.com']);
      expect(backend.passwords, [' secret ']);
      expect(backend.profiles, {'owner-1'});
      expect(session.isAuthenticated, isTrue);
      await session.signOut();
      expect(session.isAuthenticated, isFalse);
      await repository.register(email: 'b@example.com', password: 'secret');
      expect(repository.readyOwnerId, 'owner-2');
      expect(backend.profiles, {'owner-1', 'owner-2'});
    },
  );
  test(
    'profile retry handles lost acknowledgement without a second account',
    () async {
      backend.failProfile = true;
      backend.commitBeforeFailure = true;
      await expectLater(
        repository.register(email: 'a@example.com', password: 'secret'),
        throwsA(isA<RegistrationFailure>()),
      );
      expect(repository.readyOwnerId, isNull);
      expect(repository.needsProfile, isTrue);
      await repository.completeProfile();
      expect(repository.readyOwnerId, 'owner-1');
      expect(backend.creates, 1);
    },
  );
  test(
    'session switch during profile creation cannot unlock either user',
    () async {
      backend.profileGate = Completer<void>();
      final registration = repository.register(
        email: 'a@example.com',
        password: 'secret',
      );
      final assertion = expectLater(
        registration,
        throwsA(isA<RegistrationFailure>()),
      );
      await Future<void>.delayed(Duration.zero);
      backend.changeOwner('other-owner');
      backend.profileGate!.complete();
      await assertion;
      expect(repository.readyOwnerId, isNull);
      expect(backend.profiles, isEmpty);
    },
  );
  test(
    'restore requires current owner profile, then logout revokes access',
    () async {
      backend.profiles.add('someone-else');
      backend.changeOwner('restored-owner');
      await repository.restoreSession();
      expect(repository.readyOwnerId, isNull);
      expect(repository.needsProfile, isTrue);
      await repository.completeProfile();
      await repository.restoreSession();
      expect(repository.readyOwnerId, 'restored-owner');
      backend.changeOwner(null);
      expect(repository.readyOwnerId, isNull);
    },
  );
  test(
    'view model blocks double submit, reports partial failure and retries',
    () async {
      final container = ProviderContainer(
        overrides: [
          registrationRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        registrationViewModelProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      final model = container.read(registrationViewModelProvider.notifier);
      backend.profileGate = Completer<void>();
      backend.failProfile = true;
      final first = model.submit(email: 'a@example.com', password: 'secret');
      expect(container.read(registrationViewModelProvider).busy, isTrue);
      expect(
        await model.submit(email: 'a@example.com', password: 'secret'),
        isFalse,
      );
      backend.profileGate!.complete();
      expect(await first, isFalse);
      expect(
        container.read(registrationViewModelProvider).status,
        RegistrationStatus.profilePending,
      );
      backend.failProfile = false;
      expect(await model.submit(email: '', password: ''), isTrue);
      expect(backend.creates, 1);
      expect(
        container.read(registrationViewModelProvider).status,
        RegistrationStatus.success,
      );
    },
  );
  test('provider failure is safe and does not create a profile', () async {
    backend.accountError = const RegistrationFailure(
      'This email is already registered.',
    );
    await expectLater(
      repository.register(email: 'a@example.com', password: 'secret'),
      throwsA(isA<RegistrationFailure>()),
    );
    expect(backend.profiles, isEmpty);
    expect(repository.needsProfile, isFalse);
  });
}
