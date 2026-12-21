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
import 'package:tarteeb/core/widgets/app_error_banner.dart';
import 'package:tarteeb/features/shared/account_deletion/application/account_deletion_view_model.dart';
import 'package:tarteeb/features/shared/account_deletion/domain/account_deletion_repository.dart';
import 'package:tarteeb/features/shared/settings/data/preferences_account_settings_cache.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-S22 cancel, verify password, queue, sign out and prevent profile recreation',
    (tester) async {
      final app = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(app);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Deletion integration requires disposable Auth and Firestore emulators.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      // Keep the emulator IME from replacing text after a failed verification.
      tester.testTextInput.register();
      addTearDown(tester.testTextInput.unregister);
      final cache = PreferencesAccountSettingsCache(
        namespace: clients.app.name,
      );
      const password = 'Emulator-deletion-only-123!';
      final email =
          'remove-${DateTime.now().microsecondsSinceEpoch}@example.test';
      const server = GetOptions(source: Source.server);
      await clients.auth.signOut();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await clients.auth.signOut();
      });
      await tester.pumpWidget(createApp(app, firebase: clients));
      await tester.pumpAndSettle();
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp)),
      );
      Future<void> tap(String label) async {
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/register');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, email);
      await tester.enterText(find.byType(TextFormField).last, password);
      await tap('Create account');
      await tap('Personal');
      await tap('Save default mode');
      final owner = clients.auth.currentUser!.uid;
      final request = clients.firestore.doc('accountDeletions/$owner');
      expect(await cache.read(owner), isNotNull);
      await tester.tap(find.byTooltip('Preferences'));
      await tester.pumpAndSettle();
      await tap('Delete account');
      await tap('Cancel');
      expect((await request.get(server)).exists, isFalse);
      await tap('Delete account');
      await tap('I understand this cannot be undone.');
      final field = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextFormField),
      );
      Future<void> submit(String value) async {
        // Allow the dialog to resize after an error and keyboard scrolling.
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.tap(field);
        await tester.pumpAndSettle();
        await tester.enterText(field, value);
        await tester.pumpAndSettle();
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        expect(
          tester.widget<TextFormField>(field).controller!.text == value,
          isTrue,
        );
        await tap('Permanently delete account');
        for (
          var i = 0;
          i < 200 && container.read(accountDeletionViewModelProvider).busy;
          i++
        ) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
      }

      await submit('incorrect-password');
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(AppErrorBanner),
        ),
        findsOneWidget,
      );
      expect((await request.get(server)).exists, isFalse);
      expect(clients.auth.currentUser?.uid, owner);
      await submit(password);
      final outcome = container.read(accountDeletionViewModelProvider);
      expect(outcome.status, DeletionStatus.queued, reason: outcome.message);
      expect(find.text('Account deletion queued'), findsOneWidget);
      expect(clients.auth.currentUser, isNull);
      expect(await cache.read(owner), isNull);

      // No worker is running in this phase. A new login must see the lock.
      await tap('Dismiss');
      await tester.enterText(find.byType(TextFormField).first, email);
      await tester.enterText(find.byType(TextFormField).last, password);
      await tap('Sign in');
      expect(find.text(DeletionPending.message), findsOneWidget);
      expect(clients.auth.currentUser, isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await clients.auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final data = (await request.get(server)).data()!;
      expect(
        data.keys,
        unorderedEquals(['confirmed', 'status', 'requestedAt', 'attemptAfter']),
      );
      expect(data['status'], 'queued');
      expect(data['confirmed'], true);
      expect(data['requestedAt'], isA<Timestamp>());
      await expectLater(
        clients.firestore.doc('users/$owner').get(server),
        throwsA(
          isA<FirebaseException>().having(
            (e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    },
  );
}
