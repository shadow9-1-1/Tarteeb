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
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-P17 suggested order reflects saved Personal tasks after refresh and reload',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError('Task order tests require Firebase emulators.');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      final clients = (await initializeFirebase(config))!;
      final now = DateTime.utc(2026, 12, 4, 23, 30);
      final suffix = DateTime.now().microsecondsSinceEpoch;
      const password = 'Personal-order-123!';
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
        final email = 'task-order-$name-$suffix@example.test';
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

      Future<void> seed(
        String id,
        String title,
        int effort, {
        TaskMode mode = TaskMode.personal,
        TaskPriority priority = TaskPriority.high,
        String due = '2026-12-05',
        bool archived = false,
        TaskStatus status = TaskStatus.toDo,
      }) => store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: DocumentMetadata(id: id, ownerId: store.ownerId),
          mode: mode,
          title: title,
          priority: priority,
          dueDate: due,
          estimatedMinutes: effort,
          status: status,
          archived: archived,
        ),
      );

      // In Cairo it is already December 5. Yesterday's task stays first
      // until it is completed, even with a low priority and a long estimate.
      await seed(
        'old',
        'Collect parcel',
        90,
        due: '2026-12-04',
        priority: TaskPriority.low,
      );
      await seed('long', 'Paint', 45);
      await seed('short', 'Call', 10);
      await seed('other', 'Campus exam', 1, mode: TaskMode.campus);
      await seed('done', 'Already complete', 1, status: TaskStatus.completed);
      await seed('hidden', 'Archived', 1, archived: true);
      final before = (await store.read(DocumentCodecs.tasks, 'old'))!;
      await mount();
      await waitFor(find.byType(HomeScreen));
      await go('/personal');
      await waitFor(find.text('First up · Collect parcel'));
      await tap(find.text('Suggested order'));
      await waitFor(find.text('1. Collect parcel'));
      expect(
        find.text('3 open tasks · 2026-12-05 · Africa/Cairo'),
        findsOneWidget,
      );
      expect(
        (await store.read(DocumentCodecs.tasks, 'old'))!.metadata.updatedAt,
        before.metadata.updatedAt,
      );

      await store.update(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: before.metadata,
          mode: TaskMode.personal,
          title: before.title,
          status: TaskStatus.completed,
          priority: before.priority,
          dueDate: before.dueDate,
          estimatedMinutes: before.estimatedMinutes,
        ),
      );
      await tap(find.text('Refresh order'));
      await waitFor(find.text('1. Call'));
      await waitFor(find.text('2. Paint'));
      await mount();
      await waitFor(find.byType(HomeScreen));
      await go('/personal/suggested-order');
      await waitFor(find.text('1. Call'));
      await waitFor(find.text('2. Paint'));
      await go('/campus/tasks');
      expect(find.text('Suggested order'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await clients.auth.signOut();
      await account('bob');
      await mount();
      await waitFor(find.byType(HomeScreen));
      await go('/personal/suggested-order');
      await waitFor(find.text('No open tasks'));
      expect(find.text('1. Call'), findsNothing);
    },
  );
}
