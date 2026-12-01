import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/authentication/application/sign_in_view_model.dart';
import 'package:tarteeb/features/shared/authentication/domain/sign_in_validation.dart';
import 'package:tarteeb/features/shared/registration/application/registration_view_model.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';
import 'package:tarteeb/features/shared/registration/data/firebase_registration_backend.dart';
import 'package:tarteeb/features/shared/registration/domain/registration_repository.dart';

import '../../../support/registration_backend.dart';

void main() {
  late MemoryRegistrationBackend backend;
  late AccountRegistrationRepository repository;
  setUp(() {
    backend = MemoryRegistrationBackend()
      ..accounts['alice@example.com'] = ('alice', ' old ')
      ..accounts['bob@example.com'] = ('bob', 'bob-secret')
      ..profiles.addAll(['alice', 'bob']);
    repository = AccountRegistrationRepository(backend);
  });
  tearDown(() async {
    repository.dispose();
    await backend.changes.close();
  });
  Future<void> login() =>
      repository.signIn(email: ' alice@example.com ', password: ' old ');

  test(
    'existing credentials normalize email only and preserve short passwords',
    () async {
      expect(SignInValidation.password('x'), isNull);
      expect(SignInValidation.password(''), isNotNull);
      expect(SignInValidation.password('x' * 4097), isNotNull);
      await login();
      expect(repository.readyOwnerId, 'alice');
      expect(backend.emails, ['alice@example.com']);
      expect(backend.passwords, [' old ']);
      expect(backend.creates, 0);
    },
  );
  test('malformed or missing credentials never reach Auth', () async {
    for (final (email, password) in [
      ('broken', 'secret'),
      ('alice@example.com', ''),
    ]) {
      await expectLater(
        repository.signIn(email: email, password: password),
        throwsA(isA<RegistrationFailure>()),
      );
    }
    expect(backend.signIns, 0);
  });
  test('wrong credentials cannot retain an earlier user session', () async {
    await login();
    await expectLater(
      repository.signIn(email: 'bob@example.com', password: 'wrong'),
      throwsA(isA<RegistrationFailure>()),
    );
    expect(repository.readyOwnerId, isNull);
    expect(backend.owner, isNull);
  });
  test(
    'profile loading gates access and retry reuses the authenticated account',
    () async {
      backend.profileGate = Completer<void>();
      backend.profiles.remove('alice');
      backend.failProfile = true;
      final attempt = login();
      final assertion = expectLater(
        attempt,
        throwsA(isA<RegistrationFailure>()),
      );
      await Future<void>.delayed(Duration.zero);
      expect(repository.readyOwnerId, isNull);
      backend.profileGate!.complete();
      await assertion;
      expect(repository.needsProfile, isTrue);
      backend.failProfile = false;
      await repository.completeProfile();
      expect(repository.readyOwnerId, 'alice');
      expect(backend.signIns, 1);
    },
  );
  test(
    'logout locks immediately, coalesces requests and clears the SDK session',
    () async {
      await login();
      backend.signOutGate = Completer<void>();
      final logout = repository.signOut();
      expect(repository.readyOwnerId, isNull);
      expect(repository.logoutRequired, isTrue);
      final second = repository.signOut();
      await Future<void>.delayed(Duration.zero);
      expect(backend.signOuts, 1);
      backend.signOutGate!.complete();
      await Future.wait([logout, second]);
      expect(backend.owner, isNull);
      expect(repository.logoutRequired, isFalse);
      await repository.restoreSession();
      expect(repository.readyOwnerId, isNull);
    },
  );
  test(
    'logout during credential authentication clears the late token',
    () async {
      backend.signInGate = Completer<void>();
      final attempt = login();
      final assertion = expectLater(
        attempt,
        throwsA(isA<RegistrationFailure>()),
      );
      final logout = repository.signOut();
      backend.signInGate!.complete();
      await assertion;
      await logout;
      expect(repository.readyOwnerId, isNull);
      expect(backend.owner, isNull);
      expect(backend.creates, 0);
    },
  );
  test(
    'logout during profile loading cannot be reversed by its late result',
    () async {
      backend.profileGate = Completer<void>();
      final attempt = login();
      final assertion = expectLater(
        attempt,
        throwsA(isA<RegistrationFailure>()),
      );
      await Future<void>.delayed(Duration.zero);
      final logout = repository.signOut();
      backend.profileGate!.complete();
      await assertion;
      await logout;
      expect(repository.readyOwnerId, isNull);
      expect(backend.owner, isNull);
    },
  );
  test('logout failure remains locked and can be retried', () async {
    await login();
    backend.signOutError = StateError('private SDK details');
    await expectLater(
      repository.signOut(),
      throwsA(isA<RegistrationFailure>()),
    );
    expect(repository.logoutRequired, isTrue);
    expect(repository.needsProfile, isFalse);
    expect(repository.readyOwnerId, isNull);
    await expectLater(login(), throwsA(isA<RegistrationFailure>()));
    await expectLater(
      repository.restoreSession(),
      throwsA(isA<RegistrationFailure>()),
    );
    backend.signOutError = null;
    await repository.signOut();
    expect(backend.owner, isNull);
    await login();
    expect(repository.readyOwnerId, 'alice');
  });
  test('invalid restored identity and external expiry revoke access', () async {
    await login();
    backend.validSession = false;
    await repository.restoreSession();
    expect(repository.readyOwnerId, isNull);
    expect(backend.owner, isNull);
    backend.validSession = true;
    await login();
    backend.changeOwner(null);
    expect(repository.readyOwnerId, isNull);
  });
  test('logout cancels delayed session restoration', () async {
    backend.changeOwner('alice');
    backend.restoreGate = Completer<void>();
    final restoring = repository.restoreSession();
    final assertion = expectLater(
      restoring,
      throwsA(isA<RegistrationFailure>()),
    );
    final logout = repository.signOut();
    backend.restoreGate!.complete();
    await assertion;
    await logout;
    expect(repository.readyOwnerId, isNull);
    expect(backend.owner, isNull);
  });
  test('credential codes share safe errors; network, disabled and quota are actionable', () {
    for (final code in [
      'invalid-credential',
      'invalid-login-credentials',
      'user-not-found',
      'wrong-password',
    ]) {
      expect(
        FirebaseRegistrationBackend.signInErrorMessage(code),
        'Email or password is incorrect. Please try again.',
      );
    }
    expect(
      FirebaseRegistrationBackend.signInErrorMessage('user-disabled'),
      contains('disabled'),
    );
    expect(
      FirebaseRegistrationBackend.signInErrorMessage('network-request-failed'),
      contains('connection'),
    );
    expect(
      FirebaseRegistrationBackend.signInErrorMessage('too-many-requests'),
      contains('wait'),
    );
    expect(
      FirebaseRegistrationBackend.signInErrorMessage('private backend text'),
      isNot(contains('private backend text')),
    );
  });
  test(
    'view model suppresses double submit and sanitizes unexpected exceptions',
    () async {
      final container = ProviderContainer(
        overrides: [
          registrationRepositoryProvider.overrideWithValue(repository),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(signInViewModelProvider, (_, _) {});
      addTearDown(subscription.close);
      final model = container.read(signInViewModelProvider.notifier);
      backend.signInGate = Completer<void>();
      backend.signInError = StateError('private backend text');
      final first = model.submit(email: 'alice@example.com', password: ' old ');
      expect(
        await model.submit(email: 'alice@example.com', password: ' old '),
        isFalse,
      );
      backend.signInGate!.complete();
      expect(await first, isFalse);
      expect(backend.signIns, 1);
      expect(
        container.read(signInViewModelProvider).message,
        isNot(contains('private backend text')),
      );
      backend.signInError = null;
      expect(
        await model.submit(email: 'alice@example.com', password: ' old '),
        isTrue,
      );
    },
  );
}
