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
import 'package:tarteeb/features/shared/settings/data/preferences_account_settings_cache.dart';
import 'package:tarteeb/features/shared/settings/domain/app_settings.dart';
import 'package:tarteeb/features/shared/settings/presentation/preferences_screen.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const phase = String.fromEnvironment('RELAUNCH_PHASE');
  const email = String.fromEnvironment('RELAUNCH_EMAIL');
  testWidgets('FR-S05/FR-S21 process relaunch $phase', (tester) async {
    final appConfig = AppConfig.parse(
      environment: const String.fromEnvironment('APP_ENV'),
      flavor: appFlavor,
    );
    final config = FirebaseConfig.fromEnvironment(appConfig);
    if (config.mode != FirebaseMode.emulator ||
        !['write', 'read'].contains(phase) ||
        !RegExp(r'^relaunch-[a-z0-9]+@example\.test$').hasMatch(email)) {
      throw StateError(
        'Use tool/verify_settings_relaunch.ps1 with the disposable demo emulators.',
      );
    }
    final clients = (await initializeFirebase(config))!;
    final cache = PreferencesAccountSettingsCache(namespace: clients.app.name);
    Future<void> checkLocalSettings(String owner) async {
      final local = await cache.read(owner);
      expect(local, isNotNull);
      expect(local!.selectedMode, TaskMode.personal);
      expect(local.theme, ThemePreference.dark);
      expect(local.notificationsEnabled, isTrue);
      expect(local.timeZone, 'Africa/Cairo');
      expect(local.focus.sessionMinutes, 45);
      expect(local.focus.soundEnabled, isFalse);
    }

    const password = 'Emulator-relaunch-only-123!';
    final bobEmail = email.replaceFirst('relaunch-', 'relaunch-b-');
    final cleanup = <String>[];
    if (phase == 'read') cleanup.add(email);
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      // The write phase deliberately leaves the SDK session for the new process.
      for (final address in cleanup) {
        await clients.auth.signInWithEmailAndPassword(
          email: address,
          password: password,
        );
        await clients.auth.currentUser!.delete();
      }
      if (phase == 'read') await clients.auth.signOut();
    });
    if (phase == 'write') {
      await clients.auth.signOut();
    } else {
      // Check native storage before the app can repopulate it from Firestore.
      expect(clients.auth.currentUser?.email, email);
      await checkLocalSettings(clients.auth.currentUser!.uid);
    }
    await tester.pumpWidget(createApp(appConfig, firebase: clients));
    await tester.pumpAndSettle();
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

    Future<void> register(String address) async {
      router().go('/register');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, address);
      await tester.enterText(find.byType(TextFormField).last, password);
      await tap('Create account');
      expect(find.text('Choose your default mode'), findsOneWidget);
      await tap('Campus');
      await tap('Save default mode');
    }

    Future<void> openPreferences() async {
      await tester.tap(find.byTooltip('Preferences'));
      await tester.pumpAndSettle();
    }

    if (phase == 'write') {
      await register(email);
      final owner = clients.auth.currentUser!.uid;
      await tester.tap(find.text('Personal').last);
      await tester.pumpAndSettle();
      expect(router().routeInformationProvider.value.uri.path, '/personal');
      await openPreferences();
      await tester.tap(find.byType(DropdownButtonFormField<ThemePreference>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark').last);
      await tester.pumpAndSettle();
      await edit('Time zone', 'Africa/Cairo');
      await tap('Notifications');
      await edit('Session minutes', '45');
      await edit('Short break minutes', '7');
      await edit('Long break minutes', '20');
      await edit('Sessions before long break', '3');
      await tap('Auto-start breaks');
      await tap('Auto-start sessions');
      await tap('Sound');
      await tap('Save preferences');
      expect(find.text('Preferences saved.'), findsOneWidget);
      await checkLocalSettings(owner);
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      final data =
          (await clients.firestore
                  .doc('users/$owner')
                  .get(const GetOptions(source: Source.server)))
              .data()!;
      expect(data['defaultMode'], 'campus');
      expect(data['lastMode'], 'personal');
      expect(data['theme'], 'dark');
      expect(data['notificationsEnabled'], true);
      expect(data['timeZone'], 'Africa/Cairo');
      expect(data['focusSettings']['sessionMinutes'], 45);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
    } else {
      // No login in this phase: native Auth and server preferences must restore.
      expect(clients.auth.currentUser?.email, email);
      final owner = clients.auth.currentUser!.uid;
      expect(router().routeInformationProvider.value.uri.path, '/personal');
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      await openPreferences();
      expect(
        tester.widget<TextFormField>(input('Time zone')).controller!.text,
        'Africa/Cairo',
      );
      for (final entry in {
        'Session minutes': '45',
        'Short break minutes': '7',
        'Long break minutes': '20',
        'Sessions before long break': '3',
      }.entries) {
        expect(
          tester.widget<TextFormField>(input(entry.key)).controller!.text,
          entry.value,
        );
      }
      final switches = tester
          .widgetList<PreferenceSwitch>(find.byType(PreferenceSwitch))
          .toList();
      expect(switches.map((item) => item.value), [true, true, true, false]);
      await tester.tap(find.byTooltip('Sign out'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.system,
      );
      await register(bobEmail);
      cleanup.add(bobEmail);
      final second = await cache.read(clients.auth.currentUser!.uid);
      expect(second?.selectedMode, TaskMode.campus);
      expect(second?.theme, ThemePreference.system);
      await checkLocalSettings(owner);
      expect(router().routeInformationProvider.value.uri.path, '/campus');
      await openPreferences();
      expect(
        tester.widget<TextFormField>(input('Time zone')).controller!.text,
        'UTC',
      );
      expect(
        tester.widget<TextFormField>(input('Session minutes')).controller!.text,
        '25',
      );
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.system,
      );
      await expectLater(
        clients.firestore
            .doc('users/$owner')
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
        clients.firestore.doc('users/$owner').update({
          'theme': 'light',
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
      await tester.enterText(find.byType(TextFormField).first, email);
      await tester.enterText(find.byType(TextFormField).last, password);
      await tap('Sign in');
      expect(router().routeInformationProvider.value.uri.path, '/personal');
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
    }
    expect(tester.takeException(), isNull);
  });
}
