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
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-P04 standalone block survives reload and stays private to Personal',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError(
          'Time block tests require emulators; live projects are forbidden.',
        );
      }
      final clients = (await initializeFirebase(config))!;
      final now = DateTime.utc(2026, 12, 4, 12);
      final suffix = DateTime.now().microsecondsSinceEpoch;
      const password = 'Personal-checklist-123!';
      final emails = <String>[];
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        for (final email in emails) {
          await clients.auth.signInWithEmailAndPassword(
            email: email,
            password: password,
          );
          await clients.auth.currentUser!.delete();
        }
        await clients.auth.signOut();
      });
      await clients.auth.signOut();
      Future<OwnerDocumentStore> account(String name) async {
        final email = 'personal-block-$name-$suffix@example.test';
        await clients.auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        );
        emails.add(email);
        final store = OwnerDocumentStore(
          auth: clients.auth,
          firestore: clients.firestore,
        );
        await store.create(
          DocumentCodecs.users,
          UserDocument(
            metadata: store.newMetadata(profile: true),
            displayName: name,
            timeZone: 'Africa/Cairo',
            defaultMode: TaskMode.personal,
            defaultModeSelected: true,
          ),
        );
        return store;
      }

      final store = await account('alice');
      Future<void> mount() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
        await tester.pumpWidget(
          createApp(appConfig, firebase: clients, dashboardClock: () => now),
        );
        await tester.pumpAndSettle();
      }

      Future<void> go(String path) async {
        GoRouter.of(tester.element(find.byType(Scaffold).first)).go(path);
        await tester.pumpAndSettle();
      }

      Future<void> tap(Finder finder) async {
        await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
        await tester.pumpAndSettle();
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      const title = 'Quiet reading';
      await mount();
      await go('/personal/calendar');
      await tap(find.text('Day'));
      await tap(find.text('Add time block'));
      Future<void> enter(String label, String value) async {
        final field = find.widgetWithText(TextFormField, label);
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.enterText(field, value);
      }

      await enter('Title', '  $title  ');
      await enter('Start time', '13:00');
      await enter('End time', '13:00');
      await tap(find.text('Save time block'));
      expect(find.text('End must be later than start.'), findsOneWidget);
      final events = clients.firestore.collection(
        'users/${store.ownerId}/calendarEvents',
      );
      const server = GetOptions(source: Source.server);
      expect(
        (await events.where('mode', isEqualTo: 'personal').get(server)).docs,
        isEmpty,
      );
      await enter('End time', '15:00');
      await tap(find.text('Save time block'));
      expect(find.text(title), findsOneWidget);
      final saved =
          (await events.where('mode', isEqualTo: 'personal').get(server))
              .docs
              .single;
      expect(saved['ownerId'], store.ownerId);
      expect(saved['title'], title);
      expect(saved['sourceType'], isNull);
      expect(saved['sourceId'], isNull);
      expect(saved['timeZone'], 'Africa/Cairo');
      expect(
        (saved['startsAt'] as Timestamp).toDate().toUtc(),
        DateTime.utc(2026, 12, 4, 11),
      );
      expect(
        (saved['endsAt'] as Timestamp).toDate().toUtc(),
        DateTime.utc(2026, 12, 4, 13),
      );

      await mount();
      await go('/personal/planner');
      expect(find.text(title), findsOneWidget);
      expect(find.text('2026-12-04 13:00 – 2026-12-04 15:00'), findsOneWidget);
      await go('/personal');
      await tester.scrollUntilVisible(
        find.text(title),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Ongoing'), findsOneWidget);
      await go('/campus/calendar');
      expect(find.text('Campus calendar'), findsOneWidget);
      expect(find.text('Add time block'), findsNothing);
      expect(find.text(title), findsNothing);

      await clients.auth.signOut();
      await account('bob');
      await mount();
      await go('/personal/planner');
      expect(find.text('Add time block'), findsOneWidget);
      expect(find.text(title), findsNothing);
      await expectLater(
        saved.reference.get(server),
        throwsA(isA<FirebaseException>()),
      );
    },
  );
}
