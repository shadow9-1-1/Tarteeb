import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/settings/data/preferences_language_repository.dart';
import 'package:tarteeb/features/shared/settings/domain/language_repository.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('FR-S24 restores Arabic across modes and isolates accounts', (
    tester,
  ) async {
    final app = AppConfig.parse(
      environment: const String.fromEnvironment('APP_ENV'),
      flavor: appFlavor,
    );
    final config = FirebaseConfig.fromEnvironment(app);
    if (config.mode != FirebaseMode.emulator) {
      throw StateError('Language tests require disposable Firebase emulators.');
    }
    final clients = (await initializeFirebase(config))!;
    final suffix = DateTime.now().microsecondsSinceEpoch;
    const password = 'Language-only-123!';

    final languages = PreferencesLanguageRepository(clients.app.name);
    await languages.write(null, AppLanguage.en);
    Future<void> unmount() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }

    addTearDown(() async {
      await unmount();
      await clients.auth.signOut();
    });

    Future<OwnerDocumentStore> account(String name, TaskMode mode) async {
      await clients.auth.signOut();
      await clients.auth.createUserWithEmailAndPassword(
        email: 'language-$name-$suffix@example.test',
        password: password,
      );
      final store = OwnerDocumentStore(
        auth: clients.auth,
        firestore: clients.firestore,
      );
      await store.create(
        DocumentCodecs.users,
        UserDocument(
          metadata: store.newMetadata(profile: true),
          displayName: name,
          timeZone: 'UTC',
          defaultMode: mode,
          defaultModeSelected: true,
        ),
      );
      return store;
    }

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    Future<void> launch() async {
      await tester.pumpWidget(createApp(app, firebase: clients));
      await tester.pumpAndSettle();
    }

    final alice = await account('alice', TaskMode.campus);
    await launch();
    await tap(find.byTooltip('Language'));
    await tester.tapAt(tester.getCenter(find.text('العربية')));
    await tester.pumpAndSettle();
    expect(
      Directionality.of(tester.element(find.text('الجامعة'))),
      TextDirection.rtl,
    );
    await tap(find.text('شخصي'));
    expect(find.text('يومك الشخصي'), findsOneWidget);
    await tap(find.byTooltip('التفضيلات'));
    expect(find.text('الاسم المعروض'), findsOneWidget);
    await tester.ensureVisible(find.text('تصدير بياناتي'));
    expect(find.text('تصدير بياناتي'), findsOneWidget);
    await unmount();

    expect(await languages.read(alice.ownerId), AppLanguage.ar);
    await launch();
    expect(find.byTooltip('التفضيلات'), findsOneWidget);
    expect(find.text('يومك الشخصي'), findsOneWidget);
    await unmount();

    await account('bob', TaskMode.personal);
    await launch();
    expect(find.byTooltip('Preferences'), findsOneWidget);
    expect(
      Directionality.of(tester.element(find.text('Personal'))),
      TextDirection.ltr,
    );
    expect(await languages.read(null), AppLanguage.en);
  });
}
