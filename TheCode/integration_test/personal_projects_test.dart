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
import 'package:tarteeb/features/shared/tasks/domain/task.dart';
import 'package:tarteeb/features/shared/planning/data/document_codec.dart';
import 'package:tarteeb/features/shared/planning/data/owner_document_store.dart';
import 'package:tarteeb/features/shared/planning/domain/planning_document.dart';
import 'package:tarteeb/features/shared/tasks/domain/task_mode.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'FR-P10 group, reload and unassign tasks in a private Personal project',
    (tester) async {
      final appConfig = AppConfig.parse(
        environment: const String.fromEnvironment('APP_ENV'),
        flavor: appFlavor,
      );
      final config = FirebaseConfig.fromEnvironment(appConfig);
      if (config.mode != FirebaseMode.emulator) {
        throw StateError('Project tests require Firebase emulators.');
      }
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
        final email = 'personal-projects-$name-$suffix@example.test';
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

      // Cairo has moved into December 5. The open task was due on the 4th.
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: DocumentMetadata(id: 'paint', ownerId: store.ownerId),
          mode: TaskMode.personal,
          title: 'Paint',
          dueDate: '2026-12-04',
          notes: 'Keep my notes',
          tags: const ['house'],
          checklist: TaskChecklist(const [
            ChecklistItem(id: 'prep', title: 'Prepare', isCompleted: true),
          ]),
        ),
      );
      await store.create(
        DocumentCodecs.tasks,
        TaskDocument(
          metadata: DocumentMetadata(id: 'shop', ownerId: store.ownerId),
          mode: TaskMode.personal,
          title: 'Shop',
          status: TaskStatus.completed,
        ),
      );
      final before = await store.read(DocumentCodecs.tasks, 'shop');
      await mount();
      await go('/personal');
      await tap(find.text('Projects'));
      await waitFor(find.textContaining('No projects yet'));
      await tap(find.text('Add project'));
      await tester.enterText(find.byType(TextFormField), '  Home  ');
      await tap(find.text('Save project'));
      await waitFor(find.text('Home'));
      final project = (await store.list(
        DocumentCodecs.projects,
        TaskMode.personal,
      )).single;
      expect(project.title, 'Home');

      Future<void> assign(String id, String name) async {
        await go('/personal/tasks/$id');
        await tap(find.byKey(ValueKey('assign-$id')));
        await tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text(name),
          ),
        );
        await tap(find.text('Save changes'));
        await waitFor(
          find.text(
            name == 'No project' ? 'Assign project' : 'Project · $name',
          ),
        );
      }

      await assign('paint', 'Home');
      await assign('shop', 'Home');
      await go('/personal/projects');
      await waitFor(find.text('1 of 2 complete · 1 overdue'));
      await tap(find.text('Rename project'));
      await tester.enterText(find.byType(TextFormField), 'House');
      await tap(find.text('Save project'));
      await waitFor(
        find.descendant(of: find.byType(Card), matching: find.text('House')),
      );
      await mount();
      await go('/personal');
      await waitFor(find.text('Project overview'));
      await waitFor(find.text('House'));
      await waitFor(find.text('1 of 2 complete · 1 overdue'));
      final paint = (await store.read(DocumentCodecs.tasks, 'paint'))!;
      final shop = (await store.read(DocumentCodecs.tasks, 'shop'))!;
      expect(paint.projectId, project.metadata.id);
      expect(shop.projectId, paint.projectId);
      expect(shop.completedAt, before!.completedAt);
      expect(paint.notes, 'Keep my notes');
      expect(paint.tags, ['house']);
      expect(paint.checklist.completed, 1);
      expect(paint.dueDate, '2026-12-04');
      expect(
        await store.list(DocumentCodecs.projects, TaskMode.campus),
        isEmpty,
      );

      await assign('paint', 'No project');
      await go('/personal/projects');
      await waitFor(find.text('Unassigned tasks'));
      await waitFor(find.text('1 of 1 complete · 0 overdue'));
      expect(
        (await store.read(DocumentCodecs.tasks, 'paint'))!.projectId,
        isNull,
      );
      expect(
        (await store.read(DocumentCodecs.tasks, 'shop'))!.projectId,
        project.metadata.id,
      );
      await go('/campus/tasks');
      expect(find.text('Projects'), findsNothing);
      expect(find.text('House'), findsNothing);
      await clients.auth.signOut();
      await account('bob');
      await mount();
      await go('/personal/projects');
      await waitFor(find.textContaining('No projects yet'));
      expect(find.text('House'), findsNothing);
      expect(find.text('Paint'), findsNothing);
      await expectLater(
        clients.firestore
            .doc('users/${store.ownerId}/projects/${project.metadata.id}')
            .get(const GetOptions(source: Source.server)),
        throwsA(isA<FirebaseException>()),
      );
    },
  );
}
