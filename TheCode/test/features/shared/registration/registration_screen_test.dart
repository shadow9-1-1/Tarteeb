import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tarteeb/app/routing/registered_auth_session.dart';
import 'package:tarteeb/app/registration_composition.dart';
import 'package:tarteeb/features/shared/tasks/application/task_providers.dart';
import 'package:tarteeb/app/tarteeb_app.dart';
import 'package:tarteeb/features/shared/registration/application/registration_view_model.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';
import 'package:tarteeb/features/shared/registration/domain/registration_repository.dart';
import 'package:tarteeb/features/shared/registration/presentation/registration_screen.dart';

import '../../../support/navigation.dart';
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
  Widget screen({VoidCallback? success}) => ProviderScope(
    overrides: [registrationRepositoryProvider.overrideWithValue(repository)],
    child: MaterialApp(
      home: RegistrationScreen(
        onBack: () {},
        onSignIn: () {},
        onRegistered: success ?? () {},
      ),
    ),
  );
  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(find.byType(TextFormField).first, 'a@example.com');
    await tester.enterText(find.byType(TextFormField).last, ' secret ');
  }

  testWidgets(
    'invalid input displays field errors; password is hidden and can be revealed',
    (tester) async {
      await tester.pumpWidget(screen());
      await tapVisible(tester, find.text('Create account'));
      expect(find.text('Enter your email address.'), findsOneWidget);
      expect(find.text('Enter a password.'), findsOneWidget);
      expect(backend.emails, isEmpty);
      await fill(tester);
      expect(
        tester.widget<TextField>(find.byType(TextField).last).obscureText,
        isTrue,
      );
      await tapVisible(tester, find.text('Show password'));
      expect(
        tester.widget<TextField>(find.byType(TextField).last).obscureText,
        isFalse,
      );
    },
  );

  testWidgets(
    'loading prevents duplicate submissions and success waits for profile',
    (tester) async {
      var successes = 0;
      backend.profileGate = Completer<void>();
      await tester.pumpWidget(screen(success: () => successes++));
      await fill(tester);
      await tester.ensureVisible(find.text('Create account'));
      await tester.tap(find.text('Create account'));
      await tester.pump();
      expect(find.text('Creating your private account'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(successes, 0);
      expect(repository.readyOwnerId, isNull);
      backend.profileGate!.complete();
      await tester.pumpAndSettle();
      expect(successes, 1);
      expect(backend.creates, 1);
      expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        isEmpty,
      );
    },
  );

  testWidgets(
    'partial failure offers retry without asking for credentials again',
    (tester) async {
      backend.failProfile = true;
      await tester.pumpWidget(screen());
      await fill(tester);
      await tapVisible(tester, find.text('Create account'));
      expect(
        find.textContaining('private profile could not be confirmed'),
        findsOneWidget,
      );
      expect(find.byType(TextFormField), findsNothing);
      backend.failProfile = false;
      await tapVisible(tester, find.text('Retry setup'));
      expect(backend.creates, 1);
      expect(repository.readyOwnerId, 'owner-1');
    },
  );

  testWidgets('duplicate email errors remain recoverable', (tester) async {
    backend.accountError = const RegistrationFailure(
      'This email is already registered.',
    );
    await tester.pumpWidget(screen());
    await fill(tester);
    await tapVisible(tester, find.text('Create account'));
    expect(find.text('This email is already registered.'), findsOneWidget);
    backend.accountError = null;
    await tester.enterText(
      find.byType(TextFormField).first,
      'different@example.com',
    );
    await tapVisible(tester, find.text('Create account'));
    expect(backend.emails.last, 'different@example.com');
    expect(repository.readyOwnerId, isNotNull);
  });

  testWidgets('registration opens one empty planner without a mode prompt', (
    tester,
  ) async {
    final navigation = testNavigation(
      auth: RegisteredAuthSession(repository),
      store: MemoryNavigationStore(),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          registrationRepositoryProvider.overrideWithValue(repository),
          taskRepositoryProvider.overrideWith(composeSessionTaskRepository),
        ],
        child: TarteebApp(navigation: navigation, initialLocation: '/register'),
      ),
    );
    await tester.pumpAndSettle();
    await fill(tester);
    await tapVisible(tester, find.text('Create account'));
    expect(find.text('Choose your starting space'), findsNothing);
    expect(find.text('Task Groups'), findsOneWidget);
    expect(find.text('Your day is clear'), findsOneWidget);
    expect(navigation.auth.isAuthenticated, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('small screen with large text supports form and errors', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 3;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(screen());
    await tapVisible(tester, find.text('Create account'));
    expect(tester.takeException(), isNull);
    expect(find.text('Enter your email address.'), findsOneWidget);
  });
}
