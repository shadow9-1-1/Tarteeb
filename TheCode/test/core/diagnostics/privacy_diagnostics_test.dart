import 'dart:async';
import 'dart:ui';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/core/diagnostics/runtime_error_boundary.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/core/firebase/repository_error_mapping.dart';
import 'package:tarteeb/core/state/repository_async.dart';
import 'package:tarteeb/core/widgets/repository_error.dart';
import 'package:tarteeb/features/shared/password_reset/data/firebase_password_reset_repository.dart';
import 'package:tarteeb/features/shared/password_reset/domain/password_reset_repository.dart';

const privatePayload =
    'student@example.com password=Secret123 notes=PRIVATE_NOTE '
    'users/PRIVATE_UID/tasks/PRIVATE_ID token=PRIVATE_TOKEN';

class UnprintableError implements Exception {
  @override
  String toString() => throw StateError('Must never stringify an error');
}

void main() {
  late List<String> logs;
  setUp(() {
    logs = [];
    final previous = debugPrint;
    debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
    addTearDown(() => debugPrint = previous);
  });

  void expectSafeLogs() {
    expect(logs, isNotEmpty);
    for (final line in logs) {
      expect(
        RegExp(
          r'^\[tarteeb\] event=[A-Za-z]+ failure=[A-Za-z]+ writeMayHaveCommitted=(true|false)$',
        ).hasMatch(line),
        isTrue,
        reason: 'Only fixed classification values may leave the boundary.',
      );
      for (final secret in privatePayload.split(' ')) {
        expect(line, isNot(contains(secret)));
      }
    }
  }

  test(
    'SDK fields and arbitrary codes are dropped, uncertain writes retained',
    () {
      final failure = mapRepositoryError(
        FirebaseException(
          plugin: privatePayload,
          code: 'unavailable',
          message: privatePayload,
        ),
        writing: true,
      );
      expect(failure.kind, FailureKind.network);
      expect(failure.writeMayHaveCommitted, isTrue);
      expect(
        repositoryWriteMessage(failure, 'Save failed.'),
        contains('Check the record'),
      );
      mapRepositoryError(
        FirebaseException(plugin: privatePayload, code: privatePayload),
      );
      mapRepositoryError(FormatException(privatePayload, privatePayload));
      mapRepositoryError(ArgumentError.value(privatePayload, privatePayload));
      mapRepositoryError(UnprintableError());
      expectSafeLogs();
    },
  );

  test('provider read boundary never formats arbitrary failures', () async {
    await expectLater(
      loadRepository<void>(() => throw UnprintableError()),
      throwsA(isA<RepositoryFailure>()),
    );
    expectSafeLogs();
  });

  test(
    'reset logs omit email and SDK details and timeout allows recovery',
    () async {
      Object? error = FirebaseAuthException(
        code: 'network-request-failed',
        message: privatePayload,
        email: 'student@example.com',
      );
      final repository = FirebasePasswordResetRepository.withSender((
        email,
      ) async {
        if (error != null) throw error;
      });
      for (final failure in [
        error,
        TimeoutException(privatePayload),
        UnprintableError(),
      ]) {
        error = failure;
        await expectLater(
          repository.sendResetEmail('student@example.com'),
          throwsA(
            isA<PasswordResetFailure>().having(
              (failure) => failure.message,
              'safe recovery message',
              isNot(contains(privatePayload)),
            ),
          ),
        );
      }
      error = null;
      await repository.sendResetEmail('student@example.com');
      expectSafeLogs();
    },
  );

  test(
    'reset account-existence responses produce no diagnostic signal',
    () async {
      for (final code in [
        'user-not-found',
        'email-not-found',
        'user-disabled',
      ]) {
        final repository = FirebasePasswordResetRepository.withSender((
          _,
        ) async {
          throw FirebaseAuthException(code: code, message: privatePayload);
        });
        await repository.sendResetEmail('student@example.com');
      }
      expect(logs, isEmpty);
    },
  );

  testWidgets('runtime handlers omit details and show dismissible recovery', (
    tester,
  ) async {
    final frameworkHandler = FlutterError.onError;
    final platformHandler = PlatformDispatcher.instance.onError;
    final builder = ErrorWidget.builder;
    try {
      installRuntimeErrorHandlers();
      final details = FlutterErrorDetails(
        exception: StateError(privatePayload),
        stack: StackTrace.fromString(privatePayload),
        context: ErrorDescription(privatePayload),
        informationCollector: () => [ErrorDescription(privatePayload)],
      );
      final fallback = ErrorWidget.builder(details) as ErrorWidget;
      expect(fallback.message, runtimeRecoveryMessage);
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => RuntimeErrorSurface(child: child!),
          home: const Scaffold(body: Text('Workspace')),
        ),
      );
      FlutterError.onError!(details);
      expect(
        PlatformDispatcher.instance.onError!(
          UnprintableError(),
          StackTrace.fromString(privatePayload),
        ),
        isTrue,
      );
      await tester.pump();
      await tester.pump();
      expect(find.text(runtimeRecoveryMessage), findsOneWidget);
      expect(find.text(privatePayload), findsNothing);
      expect(find.text('Workspace'), findsOneWidget);
      await tester.tap(find.text('Dismiss'));
      await tester.pump();
      expect(find.text(runtimeRecoveryMessage), findsNothing);
      expectSafeLogs();
    } finally {
      FlutterError.onError = frameworkHandler;
      PlatformDispatcher.instance.onError = platformHandler;
      ErrorWidget.builder = builder;
      runtimeErrorVisible.value = false;
      debugPrint = tester.binding.debugPrintOverride;
    }
  });

  testWidgets('startup distinguishes setup failures from temporary failures', (
    tester,
  ) async {
    debugPrint = tester.binding.debugPrintOverride;
    await tester.pumpWidget(const ConfigurationErrorApp());
    expect(find.textContaining('not configured correctly'), findsOneWidget);
    await tester.pumpWidget(
      const ConfigurationErrorApp(configurationFailure: false),
    );
    expect(
      find.textContaining('Check your connection and restart'),
      findsOneWidget,
    );
    expect(find.textContaining('not configured correctly'), findsNothing);
  });
}
