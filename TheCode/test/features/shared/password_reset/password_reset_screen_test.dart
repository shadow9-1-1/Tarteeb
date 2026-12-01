import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:tarteeb/app/routing/registered_auth_session.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/shared/password_reset/application/password_reset_view_model.dart';
import 'package:tarteeb/features/shared/password_reset/data/firebase_password_reset_repository.dart';
import 'package:tarteeb/features/shared/password_reset/domain/password_reset_repository.dart';
import 'package:tarteeb/features/shared/password_reset/presentation/password_reset_screen.dart';
import 'package:tarteeb/features/shared/registration/application/registration_view_model.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';

import '../../../support/navigation.dart';
import '../../../support/password_reset_sender.dart';
import '../../../support/registration_backend.dart';

void main() {
  late ControlledResetSender sender;
  late FirebasePasswordResetRepository repository;
  setUp(() {
    sender = ControlledResetSender();
    repository = FirebasePasswordResetRepository.withSender(sender.send);
  });
  Widget screen({bool enabled = true, ThemeMode theme = ThemeMode.light}) =>
      ProviderScope(
        overrides: [
          if (enabled)
            passwordResetRepositoryProvider.overrideWithValue(repository),
        ],
        child: MaterialApp(
          theme: ThemeData.light(),
          darkTheme: ThemeData.dark(),
          themeMode: theme,
          home: PasswordResetScreen(onSignIn: () {}),
        ),
      );
  Future<void> fill(WidgetTester tester, [String email = 'user@example.com']) =>
      tester.enterText(find.byType(TextFormField), email);

  testWidgets('invalid address errors stay on the field and never send', (
    tester,
  ) async {
    await tester.pumpWidget(screen());
    await tapVisible(tester, find.text('Send reset email'));
    expect(find.text('Enter your email address.'), findsOneWidget);
    await fill(tester, 'bad-address');
    await tapVisible(tester, find.text('Send reset email'));
    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(sender.emails, isEmpty);
  });
  testWidgets(
    'keyboard submit shows loading and disables duplicate sends and navigation',
    (tester) async {
      sender.gate = Completer<void>();
      await tester.pumpWidget(screen());
      await fill(tester, ' user@example.com ');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(find.text('Sending request'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      expect(find.byTooltip('Back'), findsNothing);
      expect(tester.widget<PopScope>(find.byType(PopScope)).canPop, isFalse);
      sender.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text(passwordResetConfirmation), findsOneWidget);
      expect(sender.emails, ['user@example.com']);
    },
  );
  testWidgets(
    'existing and absent addresses display the identical neutral confirmation',
    (tester) async {
      await tester.pumpWidget(screen());
      await fill(tester, 'known@example.com');
      await tapVisible(tester, find.text('Send reset email'));
      expect(find.text(passwordResetConfirmation), findsOneWidget);
      expect(find.text('Check your email'), findsOneWidget);
      await tapVisible(tester, find.text('Use another email'));
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        isEmpty,
      );
      sender.error = FirebaseAuthException(
        code: 'user-not-found',
        message: 'Account does not exist',
      );
      await fill(tester, 'unknown@example.com');
      await tapVisible(tester, find.text('Send reset email'));
      expect(find.text(passwordResetConfirmation), findsOneWidget);
      expect(find.text('Check your email'), findsOneWidget);
      expect(find.textContaining('does not exist'), findsNothing);
    },
  );
  testWidgets(
    'provider invalid-address error clears when the address is edited',
    (tester) async {
      sender.error = FirebaseAuthException(code: 'invalid-email');
      await tester.pumpWidget(screen());
      await fill(tester);
      await tapVisible(tester, find.text('Send reset email'));
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      sender.error = null;
      await fill(tester, 'corrected@example.com');
      await tester.pump();
      expect(find.text('Enter a valid email address.'), findsNothing);
      await tapVisible(tester, find.text('Send reset email'));
      expect(find.text(passwordResetConfirmation), findsOneWidget);
    },
  );
  testWidgets('throttling preserves the form and explicit retry recovers', (
    tester,
  ) async {
    sender.error = FirebaseAuthException(
      code: 'too-many-requests',
      message: 'private backend details',
    );
    await tester.pumpWidget(screen());
    await fill(tester);
    await tapVisible(tester, find.text('Send reset email'));
    expect(
      find.text('Too many requests. Please wait before trying again.'),
      findsOneWidget,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      'user@example.com',
    );
    expect(find.textContaining('private backend'), findsNothing);
    await tester.pump(const Duration(seconds: 60));
    expect(sender.emails.length, 1);
    sender.error = null;
    await tapVisible(tester, find.text('Try again'));
    expect(find.text(passwordResetConfirmation), findsOneWidget);
  });
  testWidgets('network failure never displays a successful confirmation', (
    tester,
  ) async {
    sender.error = FirebaseAuthException(code: 'network-request-failed');
    await tester.pumpWidget(screen());
    await fill(tester);
    await tapVisible(tester, find.text('Send reset email'));
    expect(find.textContaining('Check your connection'), findsOneWidget);
    expect(find.text(passwordResetConfirmation), findsNothing);
  });
  testWidgets('disabled preview collects no email', (tester) async {
    await tester.pumpWidget(screen(enabled: false));
    expect(
      find.text('Password reset is unavailable in this preview.'),
      findsOneWidget,
    );
    expect(find.byType(TextFormField), findsNothing);
    expect(find.text('Back to sign in'), findsOneWidget);
  });
  testWidgets(
    'sign-in link preserves safe return route and reset never grants access',
    (tester) async {
      final backend = MemoryRegistrationBackend();
      final account = AccountRegistrationRepository(backend);
      addTearDown(() async {
        account.dispose();
        await backend.changes.close();
      });
      final navigation = testNavigation(auth: RegisteredAuthSession(account));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            registrationRepositoryProvider.overrideWithValue(account),
            passwordResetRepositoryProvider.overrideWithValue(repository),
          ],
          child: TarteebApp(
            navigation: navigation,
            initialLocation: '/sign-in?from=/personal/tasks',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Forgot password?'));
      final router = GoRouter.of(tester.element(find.byType(Scaffold)));
      expect(router.routeInformationProvider.value.uri.path, '/reset-password');
      await fill(tester);
      await tapVisible(tester, find.text('Send reset email'));
      expect(navigation.auth.isAuthenticated, isFalse);
      expect(backend.profiles, isEmpty);
      await tapVisible(tester, find.text('Back to sign in'));
      expect(
        router.routeInformationProvider.value.uri.toString(),
        '/sign-in?from=%2Fpersonal%2Ftasks',
      );
      router.go('/personal/tasks');
      await tester.pumpAndSettle();
      expect(find.text('Sign in to Tarteeb'), findsOneWidget);
    },
  );
  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets(
      '$theme small screen and large text fit errors and confirmation',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 3;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.pumpWidget(screen(theme: theme));
        await tapVisible(tester, find.text('Send reset email'));
        await fill(tester);
        await tapVisible(tester, find.text('Send reset email'));
        await tester.ensureVisible(find.text('Back to sign in'));
        expect(find.text(passwordResetConfirmation), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
