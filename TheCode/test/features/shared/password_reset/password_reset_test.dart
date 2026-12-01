import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/features/shared/password_reset/application/password_reset_view_model.dart';
import 'package:tarteeb/features/shared/password_reset/data/firebase_password_reset_repository.dart';
import 'package:tarteeb/features/shared/password_reset/domain/password_reset_repository.dart';

import '../../../support/password_reset_sender.dart';

void main() {
  late ControlledResetSender sender;
  late FirebasePasswordResetRepository repository;
  setUp(() {
    sender = ControlledResetSender();
    repository = FirebasePasswordResetRepository.withSender(sender.send);
  });
  Matcher failure(PasswordResetFailureKind kind) =>
      throwsA(isA<PasswordResetFailure>().having((e) => e.kind, 'kind', kind));

  test(
    'invalid addresses never reach the provider; valid addresses are trimmed',
    () async {
      for (final email in [
        '',
        '  ',
        'broken',
        'a@@example.com',
        'a b@example.com',
      ]) {
        await expectLater(
          repository.sendResetEmail(email),
          failure(PasswordResetFailureKind.invalidAddress),
        );
      }
      expect(sender.emails, isEmpty);
      await repository.sendResetEmail(' user+tag@example.com ');
      expect(sender.emails, ['user+tag@example.com']);
    },
  );
  test(
    'known, absent and disabled accounts have the same successful result',
    () async {
      await repository.sendResetEmail('known@example.com');
      for (final code in [
        'user-not-found',
        'email-not-found',
        'user-disabled',
      ]) {
        sender.error = FirebaseAuthException(
          code: code,
          message: 'private account detail',
        );
        await expectLater(
          repository.sendResetEmail('unknown@example.com'),
          completes,
        );
      }
      expect(sender.emails.length, 4);
    },
  );
  test('provider invalid-address, throttling, network and availability errors are typed', () async {
    for (final (code, kind) in [
      ('invalid-email', PasswordResetFailureKind.invalidAddress),
      ('missing-email', PasswordResetFailureKind.invalidAddress),
      ('too-many-requests', PasswordResetFailureKind.throttled),
      ('quota-exceeded', PasswordResetFailureKind.throttled),
      ('network-request-failed', PasswordResetFailureKind.network),
      ('timeout', PasswordResetFailureKind.network),
      ('operation-not-allowed', PasswordResetFailureKind.unavailable),
      ('internal-error', PasswordResetFailureKind.unknown),
    ]) {
      sender.error = FirebaseAuthException(
        code: code,
        message: 'private provider detail',
      );
      await expectLater(
        repository.sendResetEmail('user@example.com'),
        failure(kind),
      );
      expect(PasswordResetFailure(kind).message, isNot(contains('private')));
    }
  });
  test('unexpected provider failures are sanitized and release the pending request', () async {
    sender.error = StateError('private response');
    await expectLater(
      repository.sendResetEmail('user@example.com'),
      failure(PasswordResetFailureKind.unknown),
    );
    sender.error = null;
    await repository.sendResetEmail('user@example.com');
    expect(sender.emails.length, 2);
  });
  test('repository prevents duplicate requests even across separate form instances', () async {
    sender.gate = Completer<void>();
    final first = repository.sendResetEmail('user@example.com');
    await expectLater(
      repository.sendResetEmail('other@example.com'),
      failure(PasswordResetFailureKind.inProgress),
    );
    expect(sender.emails, ['user@example.com']);
    sender.gate!.complete();
    await first;
    await repository.sendResetEmail('other@example.com');
    expect(sender.emails.length, 2);
  });

  ProviderContainer container() {
    final result = ProviderContainer(
      overrides: [
        passwordResetRepositoryProvider.overrideWithValue(repository),
      ],
    );
    addTearDown(result.dispose);
    final subscription = result.listen(
      passwordResetViewModelProvider,
      (_, _) {},
    );
    addTearDown(subscription.close);
    return result;
  }

  test('view model validates, blocks duplicates and requires explicit action after success', () async {
    final scope = container();
    final model = scope.read(passwordResetViewModelProvider.notifier);
    await model.submit('invalid');
    expect(
      scope.read(passwordResetViewModelProvider).status,
      PasswordResetStatus.invalidAddress,
    );
    expect(sender.emails, isEmpty);
    sender.gate = Completer<void>();
    final first = model.submit('user@example.com');
    expect(scope.read(passwordResetViewModelProvider).busy, isTrue);
    await model.submit('user@example.com');
    model.edit();
    expect(scope.read(passwordResetViewModelProvider).busy, isTrue);
    sender.gate!.complete();
    await first;
    expect(
      scope.read(passwordResetViewModelProvider).status,
      PasswordResetStatus.sent,
    );
    await model.submit('user@example.com');
    expect(sender.emails.length, 1);
    model.edit();
    await model.submit('other@example.com');
    expect(sender.emails.length, 2);
  });
  test(
    'throttling does not retry automatically and manual retry can recover',
    () async {
      final scope = container();
      final model = scope.read(passwordResetViewModelProvider.notifier);
      sender.error = FirebaseAuthException(code: 'too-many-requests');
      await model.submit('user@example.com');
      expect(
        scope.read(passwordResetViewModelProvider).status,
        PasswordResetStatus.throttled,
      );
      await scope.pump();
      expect(sender.emails.length, 1);
      sender.error = null;
      await model.submit('user@example.com');
      expect(
        scope.read(passwordResetViewModelProvider).status,
        PasswordResetStatus.sent,
      );
    },
  );
  test('disposed form ignores a late provider response', () async {
    final scope = ProviderContainer(
      overrides: [
        passwordResetRepositoryProvider.overrideWithValue(repository),
      ],
    );
    final subscription = scope.listen(
      passwordResetViewModelProvider,
      (_, _) {},
    );
    sender.gate = Completer<void>();
    final pending = scope
        .read(passwordResetViewModelProvider.notifier)
        .submit('user@example.com');
    subscription.close();
    scope.dispose();
    sender.gate!.complete();
    await expectLater(pending, completes);
  });
  test(
    'disabled composition reports unavailable without issuing a request',
    () async {
      final scope = ProviderContainer();
      addTearDown(scope.dispose);
      final subscription = scope.listen(
        passwordResetViewModelProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      await scope
          .read(passwordResetViewModelProvider.notifier)
          .submit('user@example.com');
      expect(
        scope.read(passwordResetViewModelProvider).status,
        PasswordResetStatus.failure,
      );
      expect(sender.emails, isEmpty);
    },
  );
}
