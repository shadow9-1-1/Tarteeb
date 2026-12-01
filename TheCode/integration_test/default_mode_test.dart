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
import 'package:tarteeb/features/onboarding/application/default_mode_view_model.dart';
import 'package:tarteeb/features/onboarding/presentation/default_mode_screen.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-S04 explicitly selects, persists and restores each owner default dashboard',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Default mode tests require config/emulator.json; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      const password = 'Emulator-mode-only-123!';
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final aliceEmail = 'mode-a-$suffix@example.test';
      final bobEmail = 'mode-b-$suffix@example.test';
      final created = <String>[];
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        for (final email in created) {
          await clients.auth.signInWithEmailAndPassword(
            email: email,
            password: password,
          );
          await clients.auth.currentUser!.delete();
        }
        await clients.auth.signOut();
      });
      await clients.auth.signOut();
      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(createApp(appConfig, firebase: clients));
        await tester.pumpAndSettle();
      }

      GoRouter router() =>
          GoRouter.of(tester.element(find.byType(Scaffold).first));
      Future<void> tap(String label) async {
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      Future<void> register(String email) async {
        router().go('/register');
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).first, email);
        await tester.enterText(find.byType(TextFormField).last, password);
        await tap('Create account');
        created.add(email);
        expect(find.text('Choose your default mode'), findsOneWidget);
        expect(
          tester
              .widgetList<ModeChoiceTile>(find.byType(ModeChoiceTile))
              .where((tile) => tile.selected),
          isEmpty,
        );
      }

      Future<Map<String, dynamic>> profile(String uid) async =>
          (await clients.firestore
                  .doc('users/$uid')
                  .get(const GetOptions(source: Source.server)))
              .data()!;
      await mount();
      await register(aliceEmail);
      final alice = clients.auth.currentUser!.uid;
      expect((await profile(alice))['defaultModeSelected'], false);
      await tap('Save default mode');
      expect(
        find.text('Choose Campus or Personal to continue.'),
        findsOneWidget,
      );
      // Restart before selection: a placeholder Campus value is not consent.
      await mount();
      expect(find.text('Choose your default mode'), findsOneWidget);
      router().go('/personal/tasks');
      await tester.pumpAndSettle();
      expect(
        router().routeInformationProvider.value.uri.path,
        '/onboarding/mode',
      );
      await tap('Campus');
      await tap('Personal');
      expect(
        tester
            .widgetList<ModeChoiceTile>(find.byType(ModeChoiceTile))
            .where((tile) => tile.selected)
            .single
            .mode,
        TaskMode.personal,
      );
      await tap('Save default mode');
      expect(router().routeInformationProvider.value.uri.path, '/personal');
      final aliceProfile = await profile(alice);
      expect(aliceProfile['defaultMode'], 'personal');
      expect(aliceProfile['defaultModeSelected'], true);
      expect(aliceProfile['ownerId'], alice);
      // Switching spaces does not replace the account's initial default.
      router().go('/campus');
      await tester.pumpAndSettle();
      await mount();
      expect(router().routeInformationProvider.value.uri.path, '/personal');
      expect(await profile(alice), aliceProfile);
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();
      await register(bobEmail);
      final bob = clients.auth.currentUser!.uid;
      await tap('Campus');
      await tap('Save default mode');
      expect(router().routeInformationProvider.value.uri.path, '/campus');
      expect((await profile(bob))['defaultMode'], 'campus');
      final repository = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      ).read(defaultModeRepositoryProvider)!;
      expect(await repository.select(TaskMode.personal), TaskMode.campus);
      await expectLater(
        clients.firestore
            .doc('users/$alice')
            .get(const GetOptions(source: Source.server)),
        throwsA(
          isA<FirebaseException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );
      await expectLater(
        clients.firestore.doc('users/$alice').update({
          'defaultMode': 'campus',
          'updatedAt': FieldValue.serverTimestamp(),
        }),
        throwsA(
          isA<FirebaseException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();
      router().go('/sign-in');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, aliceEmail);
      await tester.enterText(find.byType(TextFormField).last, password);
      await tap('Sign in');
      expect(router().routeInformationProvider.value.uri.path, '/personal');
      expect(await profile(alice), aliceProfile);
      expect(tester.takeException(), isNull);
    },
  );
}
