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
      // Establish the local gRPC connection before timing profile creation.
      // A cold Android VM may take longer than the SDK's first offline check.
      for (var attempt = 0; ; attempt++) {
        try {
          await clients.firestore
              .doc('users/connection-check')
              .get(const GetOptions(source: Source.server));
          fail('Signed-out profile reads must be denied.');
        } on FirebaseException catch (error) {
          if (error.code == 'permission-denied') break;
          if (error.code != 'unavailable' || attempt >= 3) rethrow;
          await Future<void>.delayed(const Duration(seconds: 2));
        }
      }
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
      // Leave the second profile new to exercise automatic setup on first login.
      await seed.signOut();

      await tester.pumpWidget(createApp(appConfig, firebase: clients));
      await tester.pumpAndSettle();
      GoRouter router() =>
          GoRouter.of(tester.element(find.byType(Scaffold).first));
      Future<void> waitFor(Finder finder) async {
        final deadline = DateTime.now().add(const Duration(seconds: 45));
        while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
          await tester.pump(const Duration(milliseconds: 150));
        }
        expect(finder, findsWidgets);
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await waitFor(finder);
        await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
        await tester.pumpAndSettle();
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      Future<void> expectPlanner() async {
        await waitFor(find.text('View Tasks'));
        expect(find.text('Task Groups'), findsOneWidget);
        expect(find.text('Campus'), findsNothing);
        expect(find.text('Personal'), findsNothing);
        expect(find.text('Pick up groceries'), findsNothing);
      }

      Future<void> logout() async {
        await tap(find.byTooltip('Tools'));
        await tester.scrollUntilVisible(
          find.text('Sign out'),
          350,
          scrollable: find.byType(Scrollable).first,
        );
        await tap(find.text('Sign out'));
        await waitFor(find.text('Sign in to Tarteeb'));
      }

      router().go('/sign-in?from=/personal/tasks');
      await tester.pumpAndSettle();
      Future<void> submit(String email, String secret) async {
        await tester.enterText(find.byType(TextFormField).first, email);
        await tester.enterText(find.byType(TextFormField).last, secret);
        await tap(find.text('Sign in'));
      }

      await submit(aliceEmail, 'wrong-password');
      await waitFor(
        find.text('Email or password is incorrect. Please try again.'),
      );
      expect(
        find.text('Email or password is incorrect. Please try again.'),
        findsOneWidget,
      );
      expect(clients.auth.currentUser, isNull);
      await submit(' $aliceEmail ', password);
      await waitFor(find.text('All dates'));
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
      await tap(find.byTooltip('Home').first);
      await expectPlanner();
      await tap(find.byTooltip('Add'));
      await tap(find.widgetWithText(ListTile, 'Add Project'));
      await tester.enterText(
        find.byType(TextFormField).first,
        'Private project',
      );
      await tester.enterText(find.byType(TextFormField).last, 'Review notes');
      await tap(find.text('Add Project').last);
      await waitFor(find.text('Private project'));
      await tap(find.byTooltip('Home').first);
      await expectPlanner();
      await tap(find.byTooltip('Add'));
      await tap(find.widgetWithText(ListTile, 'Add Task'));
      await tester.enterText(find.byType(TextFormField).first, 'Private task');
      await tap(find.byTooltip('Create task').first);
      await waitFor(find.text('Private task'));
      Future<Map<String, dynamic>> serverRecord(String kind) async {
        final snapshot = await clients.firestore
            .collection('users/$alice/$kind')
            .where('mode', isEqualTo: 'personal')
            .where('archived', isEqualTo: false)
            .get(const GetOptions(source: Source.server));
        return snapshot.docs.single.data();
      }

      final project = await serverRecord('projects');
      expect(project['ownerId'], alice);
      expect(project['title'], 'Private project');
      expect(project['description'], 'Review notes');
      expect(project['group'], 'Work');
      final task = await serverRecord('tasks');
      expect(task['ownerId'], alice);
      expect(task['title'], 'Private task');
      final routing = router();
      await logout();
      expect(clients.auth.currentUser, isNull);
      expect(find.text('Private task', skipOffstage: false), findsNothing);
      expect(find.text('Private project', skipOffstage: false), findsNothing);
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
      routing.go('/sign-in');
      await tester.pumpAndSettle();
      await submit(bobEmail, password);
      await expectPlanner();
      expect(find.text('Private Alice profile'), findsNothing);
      await tap(find.text('View Tasks'));
      await waitFor(find.text('All dates'));
      expect(find.text('Private task'), findsNothing);
      await tap(find.byTooltip('Projects'));
      await waitFor(find.textContaining('No projects yet'));
      expect(find.text('Private project'), findsNothing);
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
      await expectPlanner();
      final restored = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      expect(restored.read(registrationRepositoryProvider)!.readyOwnerId, bob);
      await logout();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(createApp(appConfig, firebase: clients));
      await tester.pumpAndSettle();
      await waitFor(find.text('Sign in to Tarteeb'));
      expect(clients.auth.currentUser, isNull);
      expect(find.byTooltip('Tools'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
