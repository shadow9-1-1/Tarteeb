import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:integration_test/integration_test.dart';
import 'package:tarteeb/app/bootstrap.dart';
import 'package:tarteeb/app/config/app_config.dart';
import 'package:tarteeb/app/config/firebase_config.dart';
import 'package:tarteeb/app/firebase_bootstrap.dart';
import 'package:tarteeb/app/home_screen.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-P15 independent and linked notes survive reload and stay private',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError('Quick note tests require Firebase emulators.');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final clients = (await initializeFirebase(config))!;
      final now = DateTime.utc(2026, 12, 4, 23, 30);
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
        final email = 'personal-notes-$name-$suffix@example.test';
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

      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: DocumentMetadata(id: 'paint', ownerId: store.ownerId),
          mode: TaskMode.personal,
          title: 'Paint',
          notes: 'Original description',
        ),
      );
      await mount();
      await waitFor(find.byType(HomeScreen));
      await go('/personal');
      await waitFor(find.text('Quick notes'));
      await tap(find.text('Quick notes'));
      await waitFor(find.text('No quick notes yet'));
      Future<void> write(String body) async {
        await tap(find.text('New note'));
        await tester.enterText(find.byType(TextFormField), body);
        await tap(find.text('Save note'));
        await waitFor(find.text(body));
        expect(find.byType(AlertDialog), findsNothing);
      }

      await write('Buy tea');
      await go('/personal/tasks/paint');
      await tap(find.text('Notes for this task'));
      await waitFor(find.text('No notes for this task'));
      await write('Bring a brush');
      expect(find.text('Buy tea'), findsNothing);

      final notes = await store.list(
        DocumentCodecs.quickNotes,
        TaskMode.personal,
      );
      expect(notes, hasLength(2));
      expect(notes.singleWhere((n) => n.body == 'Buy tea').taskId, isNull);
      expect(
        notes.singleWhere((n) => n.body == 'Bring a brush').taskId,
        'paint',
      );
      expect(
        (await store.read(DocumentCodecs.tasks, 'paint'))!.notes,
        'Original description',
      );
      await mount();
      await waitFor(find.byType(HomeScreen));
      await go('/personal/notes');
      await waitFor(find.text('Bring a brush'));
      await waitFor(find.text('Buy tea'));
      await go('/campus');
      expect(find.text('Quick notes'), findsNothing);
      expect(find.text('Bring a brush'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await clients.auth.signOut();
      await account('bob');
      await mount();
      await waitFor(find.byType(HomeScreen));
      await go('/personal');
      await waitFor(find.text('Quick notes'));
      await tap(find.text('Quick notes'));
      await waitFor(find.text('No quick notes yet'));
      expect(find.text('Buy tea'), findsNothing);
    },
  );
}
