import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/core/widgets/app_text_field.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-S17 private profile, theme and notifications persist across modes and app recreation',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Profile integration requires config/emulator.json; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      const password = 'Emulator-profile-only-123!';
      final suffix = DateTime.now().microsecondsSinceEpoch;
      final aliceEmail = 'profile-a-$suffix@example.test';
      final bobEmail = 'profile-b-$suffix@example.test';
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

      Finder input(String label) => find.descendant(
        of: find.widgetWithText(AppTextField, label),
        matching: find.byType(TextFormField),
      );
      Future<void> edit(String label, String value) async {
        await tester.ensureVisible(input(label));
        await tester.enterText(input(label), value);
        await tester.pumpAndSettle();
      }

      Future<void> register(String email) async {
        router().go('/register');
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextFormField).first, email);
        await tester.enterText(find.byType(TextFormField).last, password);
        await tap('Create account');
        created.add(email);
        await tap('Campus');
        await tap('Save default mode');
      }

      Future<void> preferences() async {
        await tester.tap(find.byTooltip('Preferences'));
        await tester.pumpAndSettle();
      }

      Future<void> theme(String label) async {
        final dropdown = find.byType(DropdownButtonFormField<ThemePreference>);
        await tester.ensureVisible(dropdown);
        await tester.tap(dropdown);
        await tester.pumpAndSettle();
        await tap(label);
      }

      Future<Map<String, dynamic>> profile(String owner) async =>
          (await clients.firestore
                  .doc('users/$owner')
                  .get(const GetOptions(source: Source.server)))
              .data()!;

      await mount();
      await register(aliceEmail);
      final alice = clients.auth.currentUser!.uid;
      final initial = await profile(alice);
      await preferences();
      await edit('Display name', '   ');
      await tap('Save preferences');
      expect(find.text('Enter a display name.'), findsOneWidget);
      expect((await profile(alice))['displayName'], initial['displayName']);
      await edit('Display name', '  Aya Smith  ');
      await edit('Time zone', 'Africa/Cairo');
      await theme('Dark');
      await tap('Notifications');
      await tap('Save preferences');
      expect(find.text('Preferences saved.'), findsOneWidget);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      final saved = await profile(alice);
      expect(saved['displayName'], 'Aya Smith');
      expect(saved['ownerId'], alice);
      expect(saved['createdAt'], initial['createdAt']);
      expect(saved['notificationsEnabled'], isTrue);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      await tap('Personal');
      await preferences();
      expect(
        tester.widget<TextFormField>(input('Display name')).controller!.text,
        'Aya Smith',
      );
      await theme('Light');
      await tap('Notifications');
      await tap('Save preferences');
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );
      await mount();
      expect(router().routeInformationProvider.value.uri.path, '/personal');
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );
      await preferences();
      expect(
        tester.widget<TextFormField>(input('Display name')).controller!.text,
        'Aya Smith',
      );
      expect((await profile(alice))['notificationsEnabled'], isFalse);
      await theme('System');
      await tap('Save preferences');
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.system,
      );
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();
      await register(bobEmail);
      await preferences();
      expect(
        tester.widget<TextFormField>(input('Display name')).controller!.text,
        'Tarteeb user',
      );
      await edit('Display name', 'Bob');
      await tap('Save preferences');
      await expectLater(
        clients.firestore.doc('users/$alice').update({
          'displayName': 'Forbidden',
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
      await tester.pumpWidget(const SizedBox.shrink());
      await clients.auth.signInWithEmailAndPassword(
        email: aliceEmail,
        password: password,
      );
      await mount();
      await preferences();
      expect(
        tester.widget<TextFormField>(input('Display name')).controller!.text,
        'Aya Smith',
      );
      expect((await profile(alice))['theme'], 'system');
    },
  );
}
