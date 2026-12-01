import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/features/shared/password_reset/domain/password_reset_repository.dart';
import 'package:tarteeb/features/shared/registration/data/account_registration_repository.dart';
import 'package:tarteeb/features/shared/registration/data/firebase_registration_backend.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'FR-S03 sends provider workflow with neutral UI and changes only the intended password',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Password reset tests require config/emulator.json; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      final accounts = AccountRegistrationRepository(
        FirebaseRegistrationBackend(
          auth: clients.auth,
          firestore: clients.firestore,
        ),
      );
      const oldPassword = 'Emulator-reset-old-123!';
      const newPassword = 'Emulator-reset-new-456!';
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final email = 'reset-$suffix@example.test';
      final otherEmail = 'reset-other-$suffix@example.test';
      final cleanupPasswords = <String, String>{};
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        accounts.dispose();
        for (final entry in cleanupPasswords.entries) {
          await clients.auth.signInWithEmailAndPassword(
            email: entry.key,
            password: entry.value,
          );
          await clients.auth.currentUser!.delete();
        }
        await clients.auth.signOut();
        // Profiles remain only in the disposable emulator; hard deletion is denied.
      });
      await clients.auth.signOut();
      await accounts.register(email: email, password: oldPassword);
      cleanupPasswords[email] = oldPassword;
      final owner = accounts.readyOwnerId!;
      final profileRef = clients.firestore.doc('users/$owner');
      // This returning-user fixture has already completed mode onboarding.
      await profileRef.update({
        'defaultModeSelected': true,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      final profileBefore = (await profileRef.get(
        const GetOptions(source: Source.server),
      )).data();
      await accounts.signOut();
      await accounts.register(email: otherEmail, password: oldPassword);
      cleanupPasswords[otherEmail] = oldPassword;
      final otherOwner = accounts.readyOwnerId!;
      await accounts.signOut();

      // This test-only, emulator-only API inspects generated email action codes.
      // Application code never fetches, persists or logs reset tokens.
      Future<List<dynamic>> codes() async {
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 10);
        try {
          final request = await client.getUrl(
            Uri.http(
              '${config.host}:9099',
              '/emulator/v1/projects/${FirebaseConfig.emulatorProjectId}/oobCodes',
            ),
          );
          final response = await request.close();
          expect(response.statusCode, 200);
          final body = jsonDecode(
            await utf8.decoder.bind(response).join(),
          ) as Map<String, dynamic>;
          return body['oobCodes'] as List<dynamic>;
        } finally {
          client.close(force: true);
        }
      }

      await tester.pumpWidget(createApp(appConfig, firebase: clients));
      await tester.pumpAndSettle();
      final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
      router.go('/sign-in?from=/personal');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Forgot password?'));
      await tester.tap(find.text('Forgot password?'));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/reset-password');
      await tester.enterText(find.byType(TextFormField), 'invalid-address');
      await tester.tap(find.text('Send reset email'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect((await codes()).where((code) => code['email'] == email), isEmpty);

      Future<void> requestReset(String address) async {
        await tester.enterText(find.byType(TextFormField), address);
        await tester.ensureVisible(find.text('Send reset email'));
        await tester.tap(find.text('Send reset email'));
        await tester.pumpAndSettle();
        expect(find.text(passwordResetConfirmation), findsOneWidget);
        expect(clients.auth.currentUser, isNull);
        expect(find.byTooltip('Sign out'), findsNothing);
      }

      await requestReset(' $email ');
      final generated = (await codes())
          .where(
            (code) =>
                code['email'] == email &&
                code['requestType'] == 'PASSWORD_RESET',
          )
          .toList();
      expect(generated.length, 1);
      final code = generated.single['oobCode'] as String;
      expect(await clients.auth.verifyPasswordResetCode(code), email);
      await tester.ensureVisible(find.text('Use another email'));
      await tester.tap(find.text('Use another email'));
      await tester.pumpAndSettle();
      await requestReset('unknown-$suffix@example.test');

      await clients.auth.confirmPasswordReset(
        code: code,
        newPassword: newPassword,
      );
      cleanupPasswords[email] = newPassword;
      expect(clients.auth.currentUser, isNull);
      await expectLater(
        clients.auth.confirmPasswordReset(code: code, newPassword: oldPassword),
        throwsA(isA<FirebaseAuthException>()),
      );
      await expectLater(
        clients.auth.signInWithEmailAndPassword(
          email: email,
          password: oldPassword,
        ),
        throwsA(isA<FirebaseAuthException>()),
      );
      expect(clients.auth.currentUser, isNull);
      await tester.ensureVisible(find.text('Back to sign in'));
      await tester.tap(find.text('Back to sign in'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, email);
      await tester.enterText(find.byType(TextFormField).last, newPassword);
      await tester.ensureVisible(find.text('Sign in'));
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Sign out'), findsOneWidget);
      expect(clients.auth.currentUser!.uid, owner);
      expect(
        (await profileRef.get(const GetOptions(source: Source.server))).data(),
        profileBefore,
      );
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();
      await clients.auth.signInWithEmailAndPassword(
        email: otherEmail,
        password: oldPassword,
      );
      expect(clients.auth.currentUser!.uid, otherOwner);
      await clients.auth.signOut();
      expect(tester.takeException(), isNull);
    },
  );
}
