import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/core/domain/repository_failure.dart';
import 'package:tarteeb/features/shared/planning/application/planning_providers.dart';
import 'package:tarteeb/features/shared/registration/application/registration_view_model.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';
import 'package:tarteeb/features/shared/registration/data/firebase_registration_backend.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'FR-S02 credentials open protected app and logout clears routes and owner state',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Authentication tests require config/emulator.json; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      final seed = AccountRegistrationRepository(
        FirebaseRegistrationBackend(
          auth: clients.auth,
          firestore: clients.firestore,
        ),
      );
      final emails = <String>[];
      const password = 'Emulator-authentication-only-123!';
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        seed.dispose();
        for (final email in emails) {
          await clients.auth.signInWithEmailAndPassword(
            email: email,
            password: password,
          );
          await clients.auth.currentUser!.delete();
        }
        await clients.auth.signOut();
        // Profile fixtures remain only in the disposable emulator; hard deletion is denied.
      });
      await clients.auth.signOut();
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final aliceEmail = 'signin-a-$suffix@example.test';
      final bobEmail = 'signin-b-$suffix@example.test';
      await seed.register(email: aliceEmail, password: password);
      emails.add(aliceEmail);
      final alice = seed.readyOwnerId!;
      await clients.firestore.doc('users/$alice').update({
        'displayName': 'Private Alice profile',
        'defaultModeSelected': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      final aliceBefore =
          (await clients.firestore
                  .doc('users/$alice')
                  .get(const GetOptions(source: Source.server)))
              .data();
      await seed.signOut();
      await seed.register(email: bobEmail, password: password);
      emails.add(bobEmail);
      final bob = seed.readyOwnerId!;
      await clients.firestore.doc('users/$bob').update({
        'defaultModeSelected': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      await seed.signOut();

      await tester.pumpWidget(createApp(appConfig, firebase: clients));
      await tester.pumpAndSettle();
      GoRouter router() =>
          GoRouter.of(tester.element(find.byType(Scaffold).first));
      router().go('/sign-in?from=/personal/tasks');
      await tester.pumpAndSettle();
      Future<void> submit(String email, String secret) async {
        await tester.enterText(find.byType(TextFormField).first, email);
        await tester.enterText(find.byType(TextFormField).last, secret);
        await tester.ensureVisible(find.text('Sign in'));
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();
      }

      await submit(aliceEmail, 'wrong-password');
      expect(
        find.text('Email or password is incorrect. Please try again.'),
        findsOneWidget,
      );
      expect(clients.auth.currentUser, isNull);
      await submit(' $aliceEmail ', password);
      expect(
        router().routeInformationProvider.value.uri.path,
        '/personal/tasks',
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      expect(
        container.read(registrationRepositoryProvider)!.readyOwnerId,
        alice,
      );
      expect(
        (await container.read(profileProvider.future))!.displayName,
        'Private Alice profile',
      );
      expect(
        (await clients.firestore
                .doc('users/$alice')
                .get(const GetOptions(source: Source.server)))
            .data(),
        aliceBefore,
      );
      final denied = throwsA(
        isA<FirebaseException>().having(
          (e) => e.code,
          'code',
          'permission-denied',
        ),
      );
      await expectLater(
        clients.firestore
            .doc('users/$bob')
            .get(const GetOptions(source: Source.server)),
        denied,
      );
      await tester.tap(find.text('Campus').last);
      await tester.pumpAndSettle();
      final routing = router();
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();
      expect(clients.auth.currentUser, isNull);
      expect(find.text('Campus tasks', skipOffstage: false), findsNothing);
      expect(find.text('Personal tasks', skipOffstage: false), findsNothing);
      await expectLater(
        container.read(profileProvider.future),
        throwsA(isA<RepositoryFailure>()),
      );
      await expectLater(
        clients.firestore
            .doc('users/$alice')
            .get(const GetOptions(source: Source.server)),
        denied,
      );
      // System Back at this root closes the Android activity. Keep the device
      // harness alive; the widget suite exercises handlePopRoute directly.
      expect(routing.canPop(), isFalse);
      routing.go('/personal/tasks/private-task/edit');
      await tester.pumpAndSettle();
      expect(routing.routeInformationProvider.value.uri.path, '/sign-in');
      routing.go('/sign-in?from=/personal');
      await tester.pumpAndSettle();
      await submit(bobEmail, password);
      expect(container.read(registrationRepositoryProvider)!.readyOwnerId, bob);
      expect(
        (await container.read(profileProvider.future))!.metadata.ownerId,
        bob,
      );
      await expectLater(
        clients.firestore
            .doc('users/$alice')
            .get(const GetOptions(source: Source.server)),
        denied,
      );

      // Recreate app composition with the native SDK session still present.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(createApp(appConfig, firebase: clients));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Sign out'), findsOneWidget);
      final restored = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      expect(restored.read(registrationRepositoryProvider)!.readyOwnerId, bob);
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(createApp(appConfig, firebase: clients));
      await tester.pumpAndSettle();
      expect(find.text('Sign in to Tarteeb'), findsOneWidget);
      expect(clients.auth.currentUser, isNull);
      expect(find.byTooltip('Sign out'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
