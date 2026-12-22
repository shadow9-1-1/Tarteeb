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
    'FR-P11 create, reload and reuse a private routine across local midnight',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError('Routine tests require Firebase emulators.');
      }
      final clients = (await initializeFirebase(config))!;
      var now = DateTime.utc(2026, 12, 4, 21, 30);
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
        final email = 'personal-routines-$name-$suffix@example.test';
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

      // Firestore transactions can outlast a frame with no scheduled animation.
      Future<void> waitFor(Finder finder) async {
        final limit = DateTime.now().add(const Duration(seconds: 30));
        while (finder.evaluate().isEmpty && DateTime.now().isBefore(limit)) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pumpAndSettle();
        expect(finder, findsOneWidget);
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

      await mount();
      await go('/personal');
      await tap(find.text('Routines'));
      await waitFor(find.textContaining('No routines yet'));
      await tap(find.text('Add routine'));
      await tester.enterText(find.byType(TextFormField).first, '  Wind down  ');
      await tap(find.text('Evening'));
      await tester.enterText(find.byType(TextFormField).last, 'Read');
      await tap(find.text('Add step'));
      await tester.enterText(find.byType(TextFormField).last, 'Stretch');
      await tap(find.text('Save routine'));
      await waitFor(find.text('0 of 2 steps complete'));
      await tap(find.text('Read'));
      await waitFor(find.text('1 of 2 steps complete'));
      Future<RoutineDocument> saved() async =>
          (await store.list(DocumentCodecs.routines, TaskMode.personal)).single;
      final routine = await saved();
      expect(routine.title, 'Wind down');
      expect(routine.type, RoutineType.evening);
      expect(routine.progressDate, '2026-12-04');
      expect(routine.steps.items.first.isCompleted, isTrue);
      expect(
        await store.list(DocumentCodecs.routines, TaskMode.campus),
        isEmpty,
      );

      await mount();
      await go('/personal');
      await waitFor(find.text('Next step · Stretch'));
      await tap(find.text('Routines'));
      await waitFor(find.text('1 of 2 steps complete'));
      await tap(find.text('Stretch'));
      await waitFor(find.text('2 of 2 steps complete'));

      // Cairo is now on the 5th, while UTC is still on the 4th.
      now = DateTime.utc(2026, 12, 4, 22, 30);
      await mount();
      await go('/personal/routines');
      await waitFor(find.text('0 of 2 steps complete'));
      await tap(find.text('Stretch'));
      await waitFor(find.text('1 of 2 steps complete'));
      final next = await saved();
      expect(next.metadata.id, routine.metadata.id);
      expect(next.progressDate, '2026-12-05');
      expect(next.steps.items.map((s) => s.isCompleted), [false, true]);
      await go('/campus/tasks');
      expect(find.text('Routines'), findsNothing);
      expect(find.text('Wind down'), findsNothing);
      await clients.auth.signOut();
      await account('bob');
      await mount();
      await go('/personal/routines');
      await waitFor(find.textContaining('No routines yet'));
      expect(find.text('Wind down'), findsNothing);
      await expectLater(
        clients.firestore
            .doc('users/${store.ownerId}/routines/${routine.metadata.id}')
            .get(const GetOptions(source: Source.server)),
        throwsA(isA<FirebaseException>()),
      );
    },
  );
}
