import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/state/repository_async.dart';
import 'package:tarteeb/features/shared/planning/application/planning_session.dart';
import 'package:tarteeb/features/shared/registration/application/registration_view_model.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';

import '../../../support/registration_backend.dart';

void main() {
  late MemoryRegistrationBackend backend;
  late AccountRegistrationRepository accounts;
  late ProviderContainer container;
  setUp(() {
    backend = MemoryRegistrationBackend();
    accounts = AccountRegistrationRepository(backend);
    container = ProviderContainer(
      overrides: [registrationRepositoryProvider.overrideWithValue(accounts)],
    );
    container.listen(planningSessionProvider, (_, _) {}, onError: (_, _) {});
  });
  tearDown(() async {
    container.dispose();
    accounts.dispose();
    await backend.changes.close();
  });
  Future<PlanningSession> register(String email) async {
    await accounts.register(email: email, password: 'secret');
    return container.read(planningSessionProvider);
  }

  test('signed-out provider recovers on login without reusing a revoked same-owner session', () async {
    expect(
      () => container.read(planningSessionProvider),
      throwsA(
        predicate(
          (e) => repositoryFailure(e!).kind == FailureKind.unauthenticated,
        ),
      ),
    );
    final first = await register('alice@example.test');
    expect(first.active, isTrue);
    backend.signOutGate = Completer<void>();
    final logout = accounts.signOut();
    expect(first.active, isFalse, reason: 'Revoke before waiting for the SDK.');
    expect(backend.owner, first.ownerId);
    backend.signOutGate!.complete();
    await logout;
    await accounts.signIn(email: 'alice@example.test', password: 'secret');
    final next = container.read(planningSessionProvider);
    expect(next.ownerId, first.ownerId);
    expect(identical(first, next), isFalse);
    expect(first.active, isFalse);
    expect(next.active, isTrue);
  });
  test('logout failure, account change and provider disposal cannot reactivate old repositories', () async {
    final first = await register('alice@example.test');
    backend.signOutError = StateError('Synthetic failure');
    await expectLater(accounts.signOut(), throwsA(anything));
    expect(first.active, isFalse);
    backend.signOutError = null;
    await accounts.signOut();
    final second = await register('bob@example.test');
    expect(second.ownerId, isNot(first.ownerId));
    expect(first.active, isFalse);
    container.invalidate(planningSessionProvider);
    final refreshed = container.read(planningSessionProvider);
    expect(second.active, isFalse);
    expect(refreshed.active, isTrue);
  });
  test('identity restoration and spontaneous auth loss invalidate previous sessions', () async {
    final first = await register('alice@example.test');
    await accounts.restoreSession();
    expect(first.active, isFalse);
    final restored = container.read(planningSessionProvider);
    backend.changeOwner(null);
    expect(restored.active, isFalse);
    expect(() => container.read(planningSessionProvider), throwsA(anything));
  });
}
